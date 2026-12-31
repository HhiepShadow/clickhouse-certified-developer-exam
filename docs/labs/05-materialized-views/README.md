# Lab 05 — Materialized Views

> Exam domains: Table engines; Schema design (materialized views) | Difficulty: Advanced | Estimated time: 45 min

## 1. Goal

Build **incremental aggregation pipelines** with materialized views:

1. a `SummingMergeTree` target (simple sums) plus an `AggregatingMergeTree` target (aggregate states),
2. `MATERIALIZED VIEW`s that feed them automatically on `INSERT`,
3. queries that read the pre-aggregated targets, and
4. a clear understanding of **why an MV only fires on `INSERT`** (never on existing data).

## 2. Prerequisites

- Lab 01 completed (`don_hang_lab` database exists).
- `don_hang.csv` at repo root; `orders` loaded (see setup).

## 3. Environment setup

Run [Lab 02](../02-create-table-and-load-csv/README.md) once. Keep its source intact. Start with fresh Lab 05 objects and stop other writes during backfill.

```sql
CREATE TABLE don_hang_lab.mv_source AS don_hang_lab.orders;
INSERT INTO don_hang_lab.mv_source SELECT * FROM don_hang_lab.orders;
SELECT count(), uniqExact(order_id) FROM don_hang_lab.mv_source;
```

Both counts should be 2,000.

An incremental MV is an **insert trigger**. When rows are inserted into the **source** table,
ClickHouse runs the MV's `SELECT` over **only the inserted block** and writes the result into the **target**.
It is *not* a periodic refresh and does *not* see rows that existed before the MV was created.

## 4. Step-by-step instructions

### Step 1 — `SummingMergeTree` target

```sql
CREATE TABLE IF NOT EXISTS don_hang_lab.orders_daily_city
(
    day     Date,
    city    LowCardinality(String),
    revenue UInt64,          -- summed
    orders  UInt32           -- summed
)
ENGINE = SummingMergeTree
ORDER BY (day, city);
```

`SummingMergeTree` replaces rows with the same sorting key with a single row during merges, summing all
**non-key numeric** columns. Grouping keys (`day`, `city`) are never summed.

### Step 2 — Materialized view feeding the target

```sql
CREATE MATERIALIZED VIEW IF NOT EXISTS don_hang_lab.mv_daily_city
TO don_hang_lab.orders_daily_city
AS
SELECT
    toDate(order_time)          AS day,
    city,
    sum(quantity * unit_price)  AS revenue,
    count()                     AS orders
FROM don_hang_lab.mv_source
GROUP BY day, city;
```

### Step 3 — Backfill existing rows (MVs don't do this)

Because the create-time MV saw an already-populated `mv_source`, backfill the target explicitly:

```sql
INSERT INTO don_hang_lab.orders_daily_city
SELECT
    toDate(order_time)          AS day,
    city,
    sum(quantity * unit_price)  AS revenue,
    count()                     AS orders
FROM don_hang_lab.mv_source
GROUP BY day, city;
```

### Step 4 — Prove the trigger: insert new rows into the source

Insert a fresh order and watch the MV append to the target automatically:

```sql
INSERT INTO don_hang_lab.mv_source
VALUES (90001, '2026-03-01 09:00:00', 'Ha Noi', 'Ca phe', 2, 35000);

SELECT day, city, revenue, orders
FROM don_hang_lab.orders_daily_city
WHERE day = '2026-03-01';
```

### Step 5 — Query the `SummingMergeTree` target

Parts may not be merged yet, so always re-aggregate with `sum()`/`GROUP BY` when reading a
`SummingMergeTree`:

```sql
SELECT day, city, sum(revenue) AS revenue, sum(orders) AS orders
FROM don_hang_lab.orders_daily_city
GROUP BY day, city
ORDER BY day, city
LIMIT 5;
```

Cross-check the target against the source:

```sql
SELECT sum(revenue) AS mv_total FROM don_hang_lab.orders_daily_city;   -- 220140000 + 70000
```

### Step 6 — `AggregatingMergeTree` variant (aggregate states)

`AggregatingMergeTree` stores **aggregate states** instead of plain numbers — needed for `avg`, `uniq`,
`quantile`, etc. The target columns use `AggregateFunction(...)` types.

```sql
CREATE TABLE IF NOT EXISTS don_hang_lab.orders_daily_city_agg
(
    day     Date,
    city    LowCardinality(String),
    revenue AggregateFunction(sum, UInt64),
    orders  AggregateFunction(count)
)
ENGINE = AggregatingMergeTree
ORDER BY (day, city);

CREATE MATERIALIZED VIEW IF NOT EXISTS don_hang_lab.mv_daily_city_agg
TO don_hang_lab.orders_daily_city_agg
AS
SELECT
    toDate(order_time)                          AS day,
    city,
    sumState(toUInt64(quantity * unit_price))   AS revenue,   -- -> aggregate state
    countState()                                AS orders
FROM don_hang_lab.mv_source
GROUP BY day, city;
```

### Step 7 — Backfill and query the aggregate-state target

```sql
INSERT INTO don_hang_lab.orders_daily_city_agg
SELECT
    toDate(order_time)                          AS day,
    city,
    sumState(toUInt64(quantity * unit_price))   AS revenue,
    countState()                                AS orders
FROM don_hang_lab.mv_source
GROUP BY day, city;

SELECT
    day,
    city,
    sumMerge(revenue) AS revenue,   -- merge states at read time
    countMerge(orders) AS orders
FROM don_hang_lab.orders_daily_city_agg
GROUP BY day, city
ORDER BY day, city
LIMIT 5;
```

> Rule of thumb: `State` on insert, `Merge` on read, always with the matching aggregate name.

## 5. Expected output

```text
-- Step 5 (first rows)
2026-01-01  Da Nang   1075000  11
2026-01-01  Ha Noi    1395000  11
2026-01-01  TP HCM    1205000  10

-- Step 5 cross-check
mv_total = 220210000        -- 220,140,000 (original) + 70,000 (step 4)

-- Step 4 (new key created by the MV)
2026-03-01  Ha Noi    70000   1
```

## 6. Verification

```sql
-- 1. Source and MV target agree (within the inserted window)
SELECT
    (SELECT sum(quantity*unit_price) FROM don_hang_lab.mv_source)               AS src_total,
    (SELECT sum(revenue) FROM don_hang_lab.orders_daily_city)                AS mv_total,
    (SELECT sumMerge(revenue) FROM don_hang_lab.orders_daily_city_agg)       AS agg_total;

-- 2. The MV exists and points at the target table
SELECT name, engine, as_select
FROM system.tables
WHERE database = 'don_hang_lab' AND name = 'mv_daily_city';
```

- `src_total = mv_total = agg_total`.
- `system.tables` lists the MV with the expected `as_select`.

## 7. Cleanup

Run after the optional challenges if you plan to do them.

```sql
DROP VIEW IF EXISTS don_hang_lab.mv_avg;
DROP VIEW IF EXISTS don_hang_lab.mv_monthly_city;
DROP TABLE IF EXISTS don_hang_lab.avg_by_city;
DROP TABLE IF EXISTS don_hang_lab.orders_monthly_city;
DROP VIEW  IF EXISTS don_hang_lab.mv_daily_city;
DROP VIEW  IF EXISTS don_hang_lab.mv_daily_city_agg;
DROP TABLE IF EXISTS don_hang_lab.orders_daily_city;
DROP TABLE IF EXISTS don_hang_lab.orders_daily_city_agg;
DROP TABLE IF EXISTS don_hang_lab.mv_source;
```

> Dropping an MV does **not** drop its target table; drop it separately (as above).

## 8. Challenge exercises

1. Add `avgState` / `avgMerge` for average order value to the `AggregatingMergeTree` variant.
2. Create a **monthly** rollup MV (`toStartOfMonth`) on top of the daily target and explain the
   "cascading MV" pattern.
3. `DETACH` the MV, insert a row, re-`ATTACH`, insert another row, and show which rows made it in. Why?

## 9. Solutions

```sql
-- 1. Pause writes during setup and backfill.
CREATE TABLE don_hang_lab.avg_by_city
(city LowCardinality(String), avg_order AggregateFunction(avg, Float64))
ENGINE = AggregatingMergeTree ORDER BY city;
CREATE MATERIALIZED VIEW don_hang_lab.mv_avg TO don_hang_lab.avg_by_city AS
SELECT city, avgState(toFloat64(quantity * unit_price)) AS avg_order
FROM don_hang_lab.mv_source GROUP BY city;
INSERT INTO don_hang_lab.avg_by_city
SELECT city, avgState(toFloat64(quantity * unit_price)) FROM don_hang_lab.mv_source GROUP BY city;

SELECT city, avgMerge(avg_order) AS avg_order_value
FROM don_hang_lab.avg_by_city
GROUP BY city;
```

```sql
-- 2. Cascading rollup: another MV reads the daily MV's TARGET table
CREATE TABLE don_hang_lab.orders_monthly_city (month Date, city LowCardinality(String), revenue UInt64)
ENGINE = SummingMergeTree ORDER BY (month, city);
CREATE MATERIALIZED VIEW don_hang_lab.mv_monthly_city
TO don_hang_lab.orders_monthly_city
AS
SELECT toStartOfMonth(day) AS month, city, sum(revenue) AS revenue
FROM don_hang_lab.orders_daily_city
GROUP BY month, city;
```

```text
3. While DETACHed the trigger is inactive, so the insert is not captured by the MV.
   After re-ATTACH only subsequent inserts are captured. The MV never backfills
   the gap; you must INSERT ... SELECT to repair it. This proves MV = insert trigger.
```
