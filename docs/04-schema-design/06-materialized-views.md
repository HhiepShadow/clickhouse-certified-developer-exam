# Materialized Views

> Module: 04-schema-design | Difficulty: Advanced | Exam weight: High

## 1. Concept

In ClickHouse a **materialized view (MV)** is an **insert trigger**, not a stored query. When rows are inserted
into a **source** table, the MV's `SELECT` runs against *only the newly inserted block* and writes the result
into a **target** table. This is the opposite of a traditional database MV, which reads the source at query time.

Key consequences:

- An MV **never reads historical data** at query time — it only sees new inserts.
- Existing data is **not backfilled** automatically; you must `INSERT INTO target SELECT ... FROM source`.
- Querying the source does **not** go through the MV. You query the **target** table to benefit.
- The heavy lifting (aggregation) happens **once, at insert time**, so downstream reads are cheap.

### Two forms

1. **With its own engine** — the MV owns hidden `.inner.<name>` storage:

   ```sql
   CREATE MATERIALIZED VIEW mv ENGINE = AggregatingMergeTree ORDER BY city AS SELECT ...;
   ```

2. **`TO target`** — the MV writes into a **pre-created** target table (preferred; the target is a normal table
   you can query and populate independently):

   ```sql
   CREATE MATERIALIZED VIEW mv TO target AS SELECT ...;
   ```

### Common patterns

- **MV + `SummingMergeTree`** — store simple additive columns; the engine sums rows sharing the sort key on merge.
- **MV + `AggregatingMergeTree` with `*State`** — store aggregation **states** (`sumState`, `uniqState`), query
  with `*Merge` (`sumMerge`, `uniqMerge`). Handles non-additive aggregates (uniq, quantile, avg).
- **Refreshable MV** — re-runs its `SELECT` on a **schedule** over the full source (not just inserts).

## 2. Syntax & Key APIs

MV + `SummingMergeTree`:

```sql
CREATE TABLE daily_city_revenue
(
    day     Date,
    city    LowCardinality(String),
    revenue UInt64,
    orders  UInt64
)
ENGINE = SummingMergeTree
ORDER BY (day, city);

CREATE MATERIALIZED VIEW mv_daily_city_revenue TO daily_city_revenue AS
SELECT toDate(order_time)            AS day,
       city,
       sum(quantity * unit_price)    AS revenue,
       count()                       AS orders
FROM don_hang
GROUP BY day, city;
```

MV + `AggregatingMergeTree` with states:

```sql
CREATE TABLE city_agg
(
    city          LowCardinality(String),
    revenue_state AggregateFunction(sum, UInt64),
    uniq_state    AggregateFunction(uniq, UInt32)
)
ENGINE = AggregatingMergeTree
ORDER BY city;

CREATE MATERIALIZED VIEW mv_city_agg TO city_agg AS
SELECT city,
       sumState(quantity * unit_price) AS revenue_state,
       uniqState(order_id)             AS uniq_state
FROM don_hang
GROUP BY city;

-- Read with *Merge
SELECT city, sumMerge(revenue_state) AS revenue, uniqMerge(uniq_state) AS uniq_orders
FROM city_agg GROUP BY city;
```

Refreshable MV:

```sql
CREATE MATERIALIZED VIEW mv_city_counts
REFRESH EVERY 1 HOUR
ENGINE = MergeTree ORDER BY city
AS SELECT city, count() AS c FROM don_hang GROUP BY city;

SYSTEM REFRESH VIEW mv_city_counts;     -- trigger now
SYSTEM WAIT VIEW mv_city_counts;        -- wait for completion
SELECT * FROM system.view_refreshes;
```

Backfill existing data:

```sql
INSERT INTO daily_city_revenue
SELECT toDate(order_time), city, sum(quantity * unit_price), count()
FROM don_hang GROUP BY toDate(order_time), city;
```

## 3. Worked Examples

### 3.1 Summing pattern

Insert raw orders; the MV aggregates them into `daily_city_revenue`, and `SummingMergeTree` collapses duplicate
`(day, city)` rows during background merges:

```sql
INSERT INTO don_hang
SELECT order_id, order_time, city, product, quantity, unit_price
FROM file('don_hang.csv', 'CSVWithNames',
          'order_id UInt32, order_time DateTime, city String, product String, quantity UInt8, unit_price UInt32');

SELECT day, city, sum(revenue) AS revenue
FROM daily_city_revenue GROUP BY day, city ORDER BY day, city;
```

Use `sum()` at read time because unmerged duplicate keys may still exist between merges.

### 3.2 Aggregating pattern (non-additive)

`uniq` cannot be summed as a number; store `uniqState` and combine with `uniqMerge`. This is why the
`AggregatingMergeTree` + `*State`/`*Merge` pattern exists.

### 3.3 Refreshable MV

Useful when the source is not append-only or you want periodic full recomputation. It is a **scheduled** job,
unlike the insert-trigger MV.

## 4. Tips & Tricks

- Prefer the **`TO target`** form so the target is an explicit, queryable table.
- Insert **already-aggregated** blocks in the MV (`GROUP BY`) to shrink the target dramatically.
- For additive metrics use `SummingMergeTree`; for `uniq`/`quantile`/`avg` use `AggregatingMergeTree` + states.
- Always **backfill** after creating the MV (or create the target and MV around a migration window).
- Read `SummingMergeTree` targets with an explicit `sum()` — rows may not be merged yet.
- Use refreshable MVs when the source isn't insert-only or when you can tolerate a refresh interval.

## 5. Common Pitfalls (Exam Traps)

- **Trap:** "A materialized view stores the query result and reflects source changes." False — it is an **insert trigger** only.
- **Trap:** expecting the MV to read **existing** rows. It does not; backfill explicitly.
- **Trap:** querying the **source** and expecting MV acceleration. Query the **target**.
- **Trap:** using `AggregatingMergeTree` but `SELECT sum(col)` instead of `sumMerge(state_col)` — you must use `*Merge`.
- **Trap:** aggregating in the MV then adding `-Merge` again downstream — double aggregation logic errors.
- **Trap:** assuming `SummingMergeTree` sums immediately; sums consolidate at **merge** time — use `sum()` at read.
- **Trap:** mixing insert-trigger MVs and refreshable MVs; refreshable ones run on a **schedule**, not per insert.

## 6. Hands-on Lab

```sql
-- 1. Source table
CREATE TABLE don_hang
(
    order_id UInt32, order_time DateTime, city LowCardinality(String),
    product LowCardinality(String), quantity UInt8, unit_price UInt32
)
ENGINE = MergeTree ORDER BY (city, order_time);

-- 2. Target + summing MV
CREATE TABLE city_revenue
(
    city    LowCardinality(String),
    revenue UInt64,
    orders  UInt64
)
ENGINE = SummingMergeTree
ORDER BY city;

CREATE MATERIALIZED VIEW mv_city_revenue TO city_revenue AS
SELECT city, sum(quantity * unit_price) AS revenue, count() AS orders
FROM don_hang GROUP BY city;

-- 3. Load data (the MV fires per insert block)
INSERT INTO don_hang
SELECT order_id, order_time, city, product, quantity, unit_price
FROM file('don_hang.csv', 'CSVWithNames',
          'order_id UInt32, order_time DateTime, city String, product String, quantity UInt8, unit_price UInt32');

-- 4. Read the aggregate
SELECT city, sum(revenue) AS revenue FROM city_revenue GROUP BY city ORDER BY revenue DESC;

-- 5. Aggregating variant with unique orders
CREATE TABLE city_uniq (city LowCardinality(String), uniq_state AggregateFunction(uniq, UInt32))
ENGINE = AggregatingMergeTree ORDER BY city;
CREATE MATERIALIZED VIEW mv_city_uniq TO city_uniq AS
SELECT city, uniqState(order_id) AS uniq_state FROM don_hang GROUP BY city;
SELECT city, uniqMerge(uniq_state) AS uniq_orders FROM city_uniq GROUP BY city;
```

## 7. Practice Exam Questions (with answers)

> Exam-style questions written for study — not leaked or official exam content.

**Q1. A ClickHouse materialized view is best described as …**
A. a stored SELECT executed on read.  B. **an insert trigger that writes to a target table.**  C. an index.
D. a partition.
**Answer: B.**

**Q2. Does an MV automatically process rows that existed before it was created?**
A. Yes.  B. **No — you must backfill explicitly.**  C. Only for `SummingMergeTree`.  D. Only after `OPTIMIZE`.
**Answer: B.**

**Q3. Which engine is designed to sum rows sharing the sort key at merge time?**
A. `ReplacingMergeTree`  B. **`SummingMergeTree`**  C. `AggregatingMergeTree`  D. `MergeTree`
**Answer: B.**

**Q4. To count unique users incrementally you should store …**
A. `count()`.  B. **`uniqState(user_id)` and read with `uniqMerge`.**  C. `sum(user_id)`.  D. `min(user_id)`.
**Answer: B.**

**Q5. Which MV form targets a pre-created table?**
A. `ENGINE = .inner`.  B. **`CREATE MATERIALIZED VIEW ... TO target AS SELECT ...`**  C. `REFRESH`.  D. `PROJECTION`.
**Answer: B.**

**Q6. You must aggregate a `SummingMergeTree` target at read time because …**
A. it never sums.  B. **duplicate keys may not be merged yet, so use `sum()`.**  C. it drops columns.
D. reads are async.
**Answer: B.**

**Q7. A refreshable MV differs from an insert-trigger MV because it …**
A. only sees inserts.  B. **re-runs its query on a schedule over the full source.**  C. cannot aggregate.
D. requires no target.
**Answer: B.**

**Q8. Which statement about querying is correct?**
A. Query the source to use the MV.  B. **Query the MV's target table to use the precomputation.**
C. `SELECT * FROM mv` returns raw rows.  D. MVs auto-rewrite source queries.
**Answer: B.**

## 8. References

- [Materialized views](https://clickhouse.com/docs/en/sql-reference/statements/create/view#materialized-view)
- [AggregatingMergeTree](https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/aggregatingmergetree)
- [SummingMergeTree](https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/summingmergetree)
- See also: [Projections](04-projections.md) · [Aggregations](../05-querying/02-aggregations.md)
