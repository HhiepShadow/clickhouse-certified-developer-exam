# Lab 03 — MergeTree Tuning

> Exam domains: Storage internals & optimization; Table engines | Difficulty: Intermediate | Estimated time: 40 min

## 1. Goal

Design a `MergeTree` table with a deliberate **`ORDER BY` (primary key)** and **`PARTITION BY`**, then
observe how data lands on disk:

1. inspect **parts** and **partitions** in `system.parts`,
2. run **`OPTIMIZE TABLE … FINAL`** to merge parts,
3. measure the effect on **`read_rows` / `query_duration_ms`** using `system.query_log`.

## 2. Prerequisites

- Lab 01 completed (`don_hang_lab` database exists).
- `don_hang.csv` at repo root (2,000 rows).
- Understanding: `ORDER BY` = primary key / sort key (marks & granule pruning); `PARTITION BY` = physical
  directory split per partition (cheap drops, fewer parts scanned).

## 3. Environment setup

```bash
cd /Users/mtt/Documents/devops/clickhouse
export HOST=$(grep '^HOST=' .env | cut -d= -f2-)
export PASSWORD=$(grep '^PASSWORD=' .env | cut -d= -f2-)
```

Enable query logging (Cloud logs queries by default; this makes the setting explicit):

```sql
SET log_queries = 1;
```

Design rationale:

| Choice | Value | Reason |
| --- | --- | --- |
| `PARTITION BY` | `toYYYYMM(order_time)` | Monthly drops/archival; keeps part count low |
| `ORDER BY` | `(city, order_time)` | Queries filter by city and time → tight granule pruning |
| `ENGINE` | `MergeTree` | No dedup/summation semantics needed |

## 4. Step-by-step instructions

### Step 1 — Create the partitioned, ordered table

```sql
CREATE TABLE IF NOT EXISTS don_hang_lab.orders_part
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(order_time)
ORDER BY (city, order_time);
```

### Step 2 — Stage the source data

Load the whole CSV once into a staging table (via the HTTP interface as in Lab 02):

```sql
CREATE TABLE IF NOT EXISTS don_hang_lab.orders_src AS don_hang_lab.orders_part;
```

```bash
curl --user "default:${PASSWORD}" \
     "https://${HOST}:8443/?query=INSERT%20INTO%20don_hang_lab.orders_src%20FORMAT%20CSVWithNames" \
     --data-binary @don_hang.csv
```

### Step 3 — Insert in batches to manufacture multiple parts

Every `INSERT` produces **at least one new part**. Three inserts (one per city) create three parts per
partition:

```sql
INSERT INTO don_hang_lab.orders_part SELECT * FROM don_hang_lab.orders_src WHERE city = 'Ha Noi';
INSERT INTO don_hang_lab.orders_part SELECT * FROM don_hang_lab.orders_src WHERE city = 'Da Nang';
INSERT INTO don_hang_lab.orders_part SELECT * FROM don_hang_lab.orders_src WHERE city = 'TP HCM';
```

### Step 4 — Inspect parts and partitions

```sql
SELECT
    partition,
    name,                       -- part folder name
    rows,
    marks,
    formatReadableSize(bytes_on_disk) AS size
FROM system.parts
WHERE database = 'don_hang_lab'
  AND table = 'orders_part'
  AND active                    -- only the currently-visible parts
ORDER BY partition, name;
```

You should see partitions **`202601`** (Jan) and **`202602`** (Feb), each split into several parts.

### Step 5 — Baseline query + measurement

Run a city + time filtered aggregation:

```sql
SELECT city, count() AS orders, sum(quantity * unit_price) AS revenue
FROM don_hang_lab.orders_part
WHERE order_time >= '2026-02-01 00:00:00'
  AND order_time <  '2026-03-01 00:00:00'
GROUP BY city
ORDER BY revenue DESC;
```

Flush logs and read what the server measured:

```sql
SYSTEM FLUSH LOGS;

SELECT read_rows, read_bytes, query_duration_ms, result_rows
FROM system.query_log
WHERE type = 'QueryFinish'
  AND event_time > now() - INTERVAL 10 MINUTE
  AND query LIKE '%FROM don_hang_lab.orders_part%'
  AND query NOT LIKE '%system.query_log%'
ORDER BY event_time_microseconds DESC
LIMIT 5;
```

Note the `read_rows` for the newest entry — that is what we compare next.

### Step 6 — Merge parts with OPTIMIZE FINAL

```sql
OPTIMIZE TABLE don_hang_lab.orders_part FINAL;
```

> `OPTIMIZE … FINAL` forces a merge of **all** parts of each partition into a single part, ignoring the
> normal background-merge schedule. It is a maintenance operation — expensive on large tables.

Verify the merge landed:

```sql
SELECT partition, count() AS parts, sum(rows) AS rows
FROM system.parts
WHERE database = 'don_hang_lab' AND table = 'orders_part' AND active
GROUP BY partition ORDER BY partition;
```

### Step 7 — Re-run the query and compare

```sql
SELECT city, count() AS orders, sum(quantity * unit_price) AS revenue
FROM don_hang_lab.orders_part
WHERE order_time >= '2026-02-01 00:00:00'
  AND order_time <  '2026-03-01 00:00:00'
GROUP BY city
ORDER BY revenue DESC;

SYSTEM FLUSH LOGS;

SELECT read_rows, query_duration_ms
FROM system.query_log
WHERE type = 'QueryFinish'
  AND event_time > now() - INTERVAL 2 MINUTE
  AND query LIKE '%FROM don_hang_lab.orders_part%'
  AND query NOT LIKE '%system.query_log%'
ORDER BY event_time_microseconds DESC
LIMIT 1;
```

## 5. Expected output

```text
Before OPTIMIZE FINAL: 202601 -> 3 parts, 202602 -> 3 parts
After  OPTIMIZE FINAL: 202601 -> 1 part,  202602 -> 1 part

Query result (correctness is unaffected by the merge):
TP HCM  68x  74690000
Ha Noi  6xx  72855000
Da Nang 6xx  72595000
```

`read_rows` after the merge is equal to or slightly lower (fewer parts → fewer boundary granules
scanned); `query_duration_ms` typically drops a little as per-part bookkeeping shrinks.

## 6. Verification

```sql
-- 1. Data is complete and unchanged by the merge
SELECT count() AS rows FROM don_hang_lab.orders_part;            -- 2000

-- 2. Each partition is now a single part
SELECT partition, count() AS parts
FROM system.parts
WHERE database='don_hang_lab' AND table='orders_part' AND active
GROUP BY partition;                                            -- parts = 1

-- 3. Primary-key pruning is visible
EXPLAIN indexes = 1
SELECT * FROM don_hang_lab.orders_part WHERE city = 'TP HCM';
```

- `count()` = `2000` (no rows lost or duplicated by the merge).
- Every partition reports exactly `1` active part.
- The `EXPLAIN` output shows the primary key / `MinMax` indexes pruning granules.

## 7. Cleanup

```sql
DROP TABLE IF EXISTS don_hang_lab.orders_part;
DROP TABLE IF EXISTS don_hang_lab.orders_src;
```

## 8. Challenge exercises

1. Recreate `orders_part` with `ORDER BY (order_time, city)` and compare the `EXPLAIN indexes = 1`
   pruning for a `WHERE city = 'Ha Noi'` query against the `(city, order_time)` version.
2. Change `PARTITION BY` to `toYYYYMMDD(order_time)` and count partitions. Why is over-partitioning
   (large part counts) harmful?
3. Use `system.parts` to compute the total number of **marks** (granules) and discuss how
   `index_granularity` (default 8192) affects them.

## 9. Solutions

```sql
-- 1. With ORDER BY (order_time, city), a city-only predicate cannot use the
--    primary key prefix, so MinMax/primary-key pruning is weaker (more rows read).
EXPLAIN indexes = 1
SELECT * FROM don_hang_lab.orders_part WHERE city = 'Ha Noi';
```

```sql
-- 2. Daily partitioning -> ~42 partitions for 6 weeks of data.
--    Too many parts per partition and too many small partitions increase merge
--    pressure and metadata/filesystem overhead; keep ~<= 1k parts per partition.
SELECT partition, count() AS parts
FROM system.parts
WHERE database='don_hang_lab' AND table='orders_part' AND active
GROUP BY partition ORDER BY length(partition) DESC;
```

```sql
-- 3. Total granule marks, and rows per mark
SELECT table, sum(marks) AS marks, sum(rows) AS rows,
       round(sum(rows) / nullIf(sum(marks), 0)) AS rows_per_mark
FROM system.parts
WHERE database='don_hang_lab' AND table='orders_part' AND active
GROUP BY table;
```

```text
Smaller index_granularity -> more marks -> tighter pruning but more metadata and
per-granule overhead. Default 8192 balances both for typical workloads.
```
