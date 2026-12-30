# Lab 08 — Performance Tuning

> Exam domains: Storage internals & optimization; Operations & monitoring | Difficulty: Advanced | Estimated time: 50 min

## 1. Goal

Use ClickHouse's query-introspection and data-skipping features to make a scan smaller and faster:

1. **`EXPLAIN`** / **`EXPLAIN PIPELINE`** / **`EXPLAIN indexes = 1`**,
2. **`PREWHERE`** vs `WHERE`,
3. **skip indexes** (`minmax`, `bloom_filter`) and **granule pruning**,
4. a **projection** for a repeated aggregation,
5. measure the effect on **`read_rows`** with `system.query_log`.

## 2. Prerequisites

- Lab 01 completed (`don_hang_lab` database exists).
- Comfort with `system.parts` from Lab 03.

## 3. Environment setup

```bash
cd /Users/mtt/Documents/devops/clickhouse
export HOST=$(grep '^HOST=' .env | cut -d= -f2-)
export PASSWORD=$(grep '^PASSWORD=' .env | cut -d= -f2-)
```

Build a 1,000,000-row table so pruning effects are measurable (a single large part):

```sql
CREATE TABLE IF NOT EXISTS don_hang_lab.metrics
(
    id    UInt64,
    ts    DateTime,          -- monotonically increasing (minmax-friendly)
    city  String,            -- low cardinality (bloom_filter-friendly)
    value UInt32
)
ENGINE = MergeTree
ORDER BY id;

TRUNCATE TABLE don_hang_lab.metrics;

INSERT INTO don_hang_lab.metrics
SELECT
    number                                  AS id,
    toDateTime('2026-01-01 00:00:00') + number AS ts,
    ['Ha Noi','Da Nang','TP HCM'][1 + number % 3] AS city,
    toUInt32(number % 1000)                 AS value
FROM numbers(1000000);
```

> Note: skipping indexes on `LowCardinality(String)` columns have restrictions, so `city` is a plain
> `String` here. `ORDER BY id` means predicates on `city`/`ts` cannot use the primary key — exactly the
> situation skip indexes are designed for.

Helper to read the latest measurement for a query:

```sql
SYSTEM FLUSH LOGS;   -- run before reading system.query_log

SELECT read_rows, read_bytes, query_duration_ms
FROM system.query_log
WHERE type = 'QueryFinish'
  AND event_time > now() - INTERVAL 10 MINUTE
  AND query LIKE '%FROM don_hang_lab.metrics%'
  AND query NOT LIKE '%system.query_log%'
ORDER BY event_time_microseconds DESC
LIMIT 5;
```

## 4. Step-by-step instructions

### Step 1 — The `EXPLAIN` family

```sql
-- Logical plan (joins, aggregations, expressions)
EXPLAIN SELECT city, count() FROM don_hang_lab.metrics WHERE city = 'Da Nang';

-- Which granules are pruned (Searched vs Selected, per index)
EXPLAIN indexes = 1
SELECT count() FROM don_hang_lab.metrics
WHERE ts >= '2026-01-05 00:00:00' AND ts < '2026-01-05 06:00:00';

-- Execution graph (sources -> transforms -> sinks; reveals parallelism)
EXPLAIN PIPELINE SELECT city, count() FROM don_hang_lab.metrics GROUP BY city;
```

`EXPLAIN indexes = 1` reports `Searched` vs `Selected` granules per index — if `PrimaryKey` selects
`1 / 8`, most of the table is already skipped.

### Step 2 — `PREWHERE` vs `WHERE`

```sql
SELECT count() FROM don_hang_lab.metrics PREWHERE city = 'Da Nang' WHERE value > 500;

EXPLAIN SELECT count() FROM don_hang_lab.metrics PREWHERE city='Da Nang' WHERE value > 500;
```

`PREWHERE` filters on the selective column first and reads the remaining columns only for survivors. It is
auto-inferred when beneficial, but writing it explicitly is the exam-level answer for reducing IO on a
selective non-key column.

### Step 3 — Baseline measurement (before any index)

```sql
-- Baseline: full scan on a non-key column
SELECT count() AS c FROM don_hang_lab.metrics WHERE city = 'Da Nang';

SYSTEM FLUSH LOGS;

SELECT read_rows, query_duration_ms
FROM system.query_log
WHERE type='QueryFinish' AND query LIKE '%FROM don_hang_lab.metrics%'
  AND query NOT LIKE '%system.query_log%'
ORDER BY event_time_microseconds DESC LIMIT 1;
```

`read_rows` should be ≈ **1,000,000** (no skipping index yet).

### Step 4 — Add skip indexes and materialize them

```sql
ALTER TABLE don_hang_lab.metrics
    ADD INDEX idx_ts ts TYPE minmax GRANULARITY 1;

ALTER TABLE don_hang_lab.metrics
    ADD INDEX idx_city city TYPE bloom_filter(0.01) GRANULARITY 1;

-- Build the indexes for parts that already exist
ALTER TABLE don_hang_lab.metrics MATERIALIZE INDEX idx_ts;
ALTER TABLE don_hang_lab.metrics MATERIALIZE INDEX idx_city;
```

> `MATERIALIZE INDEX` (or a background merge) is required for **existing** parts; new inserts get the
> index automatically.

### Step 5 — Re-measure with indexes

```sql
SELECT count() AS c FROM don_hang_lab.metrics WHERE city = 'Da Nang';

EXPLAIN indexes = 1
SELECT count() FROM don_hang_lab.metrics WHERE city = 'Da Nang';

SYSTEM FLUSH LOGS;

SELECT read_rows, query_duration_ms
FROM system.query_log
WHERE type='QueryFinish' AND query LIKE '%FROM don_hang_lab.metrics%'
  AND query NOT LIKE '%system.query_log%'
ORDER BY event_time_microseconds DESC LIMIT 1;
```

`read_rows` drops to roughly **1/3** of the table (only granules where the bloom filter may contain
`Da Nang` are read).

### Step 6 — Add a projection for a repeated aggregation

```sql
ALTER TABLE don_hang_lab.metrics
    ADD PROJECTION proj_city_day
    (
        SELECT
            city,
            toDate(ts) AS day,
            count()    AS cnt,
            sum(value) AS total
        GROUP BY city, day
    );

ALTER TABLE don_hang_lab.metrics MATERIALIZE PROJECTION proj_city_day;
```

Query **exactly** the projection's aggregation so the optimizer can substitute the (much smaller)
projection:

```sql
SELECT city, toDate(ts) AS day, count() AS cnt, sum(value) AS total
FROM don_hang_lab.metrics
GROUP BY city, day
ORDER BY city, day
LIMIT 10;

EXPLAIN
SELECT city, toDate(ts) AS day, count() AS cnt, sum(value) AS total
FROM don_hang_lab.metrics
GROUP BY city, day;
```

`EXPLAIN` should show `AggregatingProjection` being read instead of the raw table.

## 5. Expected output

```text
Step 3 (baseline):   read_rows ≈ 1000000
Step 5 (bloom idx):  read_rows ≈ 333000   (granule-aligned, ~1/3 of the table)
Step 5 (minmax idx): time-range query prunes whole granules outside the range
Step 6 (projection): EXPLAIN shows AggregatingProjection; read_rows << 1000000
```

## 6. Verification

```sql
-- 1. Indexes exist
SELECT name, type FROM system.data_skipping_indices
WHERE database='don_hang_lab' AND table='metrics';

-- 2. Projection exists
SELECT name, type FROM system.projections
WHERE database='don_hang_lab' AND table='metrics';

-- 3. Pruning is real: less than the full row count is read
SELECT read_rows FROM system.query_log
WHERE type='QueryFinish' AND query LIKE '%city%label_0%'
ORDER BY event_time_microseconds DESC LIMIT 1;
```

- `system.data_skipping_indices` lists `idx_ts` and `idx_city`.
- `system.projections` lists `proj_city_day`.
- The post-index `read_rows` is well below `1000000`.

## 7. Cleanup

```sql
DROP TABLE IF EXISTS don_hang_lab.metrics;
```

You can also remove an index/projection on their own (no table drop):

```sql
ALTER TABLE don_hang_lab.metrics DROP INDEX idx_city;
ALTER TABLE don_hang_lab.metrics DROP PROJECTION proj_city_day;
```

## 8. Challenge exercises

1. Try `ADD INDEX idx_value value TYPE minmax GRANULARITY 1` and measure a `WHERE value BETWEEN 100 AND 110`
   query. Explain why minmax does **not** help a non-monotonic column.
2. Compare a `bloom_filter` index against `set(1000)` on `city` for the `= 'Da Nang'` query.
3. Turn the projection into an `AggregatingMergeTree` projection and explain the benefit for `avg`/`uniq`.
4. Use `EXPLAIN PIPELINE` on the projection query and identify where the `ReadFromMergeTree` step is
   replaced by a projection read.

## 9. Solutions

```text
1. minmax keeps only (min,max) per granule. value cycles 0..999 inside every granule, so no
   granule is skipped. minmax only prunes ranges on columns correlated with granule order (ts, id).
4. EXPLAIN PIPELINE shows ReadFromMergeTree replaced by a projection read over far fewer rows.
```

```sql
-- 2. set() is exact for a fixed low-cardinality value set; bloom_filter is smaller, probabilistic.
ALTER TABLE don_hang_lab.metrics ADD INDEX idx_city_set city TYPE set(100) GRANULARITY 1;
ALTER TABLE don_hang_lab.metrics MATERIALIZE INDEX idx_city_set;

-- 3. AggregatingMergeTree projection keeps aggregate states (avg/uniq over the rollup).
ALTER TABLE don_hang_lab.metrics ADD PROJECTION proj_city_avg
    (SELECT city, toDate(ts) AS day, avgState(value) AS avg_value GROUP BY city, day);
```
