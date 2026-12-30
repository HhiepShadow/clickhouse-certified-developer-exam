# Query Optimization

> Module: 05-querying | Difficulty: Advanced | Exam weight: High

## 1. Concept

Query optimization in ClickHouse is mostly about **reading less**: fewer columns, fewer granules, fewer rows.
The engine is fast because it can skip data; your job is to design schemas and write queries that let it skip.
This topic ties the storage design from [Module 04](../04-schema-design/README.md) to concrete query behavior.

Key levers:

- **Column pruning** — read only the columns the query needs (never `SELECT *` in production).
- **Primary-key pruning** — filter on a **prefix** of the sort key so `EXPLAIN` shows few granules.
- **`PREWHERE`** — filter on small, selective columns before reading the rest.
- **Partition pruning** — filter on the partition expression column.
- **Skip indexes / projections** — supplemental pruning (Module 04).
- **Order-aware execution** — `optimize_read_in_order` avoids an extra sort when `ORDER BY` matches the sort key.
- **Aggregation strategy** — `optimize_aggregation_in_order`, pre-aggregation via MVs, lower-cardinality keys.
- **Settings** — control parallelism and memory (`max_threads`, `max_memory_usage`, spill-to-disk thresholds).
- **Joins** — prefer `IN`/dictionaries, put the small table on the right, pick an algorithm.

## 2. Syntax & Key APIs

`EXPLAIN` family:

```sql
EXPLAIN indexes = 1  SELECT count() FROM don_hang WHERE city = 'Ha Noi';   -- pruning detail
EXPLAIN PLAN         SELECT ...;                                          -- logical plan
EXPLAIN PIPELINE     SELECT ...;                                          -- execution pipeline
EXPLAIN SYNTAX       SELECT ...;                                          -- expansion (aliases, WITH)
EXPLAIN ESTIMATE     SELECT ...;                                          -- rows/parts estimate
EXPLAIN AST          SELECT ...;                                          -- parse tree
```

Per-query settings:

```sql
SELECT city, count() FROM don_hang GROUP BY city
SETTINGS max_threads = 8,
         max_memory_usage = 10000000000,            -- 10 GB
         max_bytes_before_external_group_by = 5000000000;
```

Session-wide:

```sql
SET max_threads = 8;
SET join_algorithm = 'grace_hash';
SET optimize_read_in_order = 1;
SET optimize_aggregation_in_order = 1;
```

Introspection:

```sql
SELECT query, read_rows, read_bytes, memory_usage, query_duration_ms
FROM system.query_log
WHERE type = 'QueryFinish'
ORDER BY query_duration_ms DESC LIMIT 10;
```

## 3. Worked Examples

### 3.1 Confirm primary-key pruning

```sql
EXPLAIN indexes = 1
SELECT count() FROM don_hang WHERE city = 'Ha Noi';
```

Output shows a `PrimaryKey` section with `Granules: n/m`. A leading-key-column filter gives a small `n`.

### 3.2 `PREWHERE` for selective I/O

```sql
SELECT city, order_time
FROM don_hang
PREWHERE quantity >= 4
WHERE unit_price > 30000;
```

### 3.3 Order-aware aggregation

```sql
-- If ORDER BY matches the sort key, no extra sort is needed
SELECT city, sum(quantity * unit_price) AS revenue
FROM don_hang
GROUP BY city
ORDER BY city
SETTINGS optimize_aggregation_in_order = 1;
```

### 3.4 Avoid a sort entirely

```sql
SELECT order_time, quantity
FROM don_hang
ORDER BY order_time          -- matches the sort key -> streaming read
LIMIT 20;
```

With `optimize_read_in_order = 1`, the engine reads already-sorted data and stops after 20 rows.

### 3.5 Prefer `IN` over a join for existence

```sql
SELECT count() FROM don_hang
WHERE product IN (SELECT product FROM products WHERE category = 'drink');
```

### 3.6 Tune memory for a big `GROUP BY`

```sql
SELECT city, product, uniq(order_id) AS orders
FROM don_hang
GROUP BY city, product
SETTINGS max_bytes_before_external_group_by = 4000000000;   -- spill to disk instead of OOM
```

## 4. Tips & Tricks

- Read `EXPLAIN indexes = 1` before and after a schema/query change — it is the fastest feedback loop.
- Match `ORDER BY` to the sort key to enable `optimize_read_in_order`.
- Use low-cardinality keys for `GROUP BY`; high-cardinality grouping is memory-heavy.
- Pre-aggregate with MVs/projections for repeated dashboards.
- Set `max_bytes_before_external_group_by`/`..._sort` so large queries spill rather than fail.
- Cap `max_threads` per query when many queries run concurrently (avoid oversubscription).
- Replace `JOIN` with `IN`, `dictGet`, or `GLOBAL JOIN` where appropriate.
- Use `LIMIT` with a matched `ORDER BY` to stop early.

## 5. Common Pitfalls (Exam Traps)

- **Trap:** filtering on a **non-prefix** key column and expecting pruning — it reads all granules.
- **Trap:** `SELECT *` reads every column; list only needed columns.
- **Trap:** an `ORDER BY` that does **not** match the sort key forces a full sort (can't stop early with `LIMIT`).
- **Trap:** big table on the right of a join → OOM hash join.
- **Trap:** raising `max_threads` blindly — more threads is not always faster; watch memory.
- **Trap:** assuming `PREWHERE` always helps — it helps when the filter is selective on a small column.
- **Trap:** ignoring `system.query_log` — it reveals the real read rows/bytes and timings.
- **Trap:** assuming a projection/MV is used without checking `EXPLAIN`.

## 6. Hands-on Lab

```sql
-- 0. Base data (sorted by city first for pruning)
CREATE TABLE don_hang
(
    order_id UInt32, order_time DateTime, city LowCardinality(String),
    product LowCardinality(String), quantity UInt8, unit_price UInt32
) ENGINE = MergeTree
PARTITION BY toYYYYMM(order_time)
ORDER BY (city, product, order_time);

INSERT INTO don_hang
SELECT order_id, order_time, city, product, quantity, unit_price
FROM file('don_hang.csv', 'CSVWithNames',
          'order_id UInt32, order_time DateTime, city String, product String, quantity UInt8, unit_price UInt32');

-- 1. Compare pruning: leading vs non-leading column
EXPLAIN indexes = 1 SELECT count() FROM don_hang WHERE city = 'Ha Noi';
EXPLAIN indexes = 1 SELECT count() FROM don_hang WHERE product = 'Ca phe';

-- 2. PREWHERE vs WHERE
SELECT count() FROM don_hang PREWHERE quantity >= 4 WHERE unit_price > 30000;
SELECT count() FROM don_hang WHERE quantity >= 4 AND unit_price > 30000;

-- 3. Order-aware read + early LIMIT
SELECT order_time, quantity FROM don_hang
ORDER BY city, product, order_time LIMIT 20
SETTINGS optimize_read_in_order = 1;

-- 4. Inspect the pipeline and recent query stats
EXPLAIN PIPELINE SELECT city, sum(quantity) FROM don_hang GROUP BY city;
SELECT query, read_rows, read_bytes, query_duration_ms
FROM system.query_log WHERE type = 'QueryFinish' ORDER BY query_duration_ms DESC LIMIT 5;
```

## 7. Practice Exam Questions (with answers)

> Exam-style questions written for study — not leaked or official exam content.

**Q1. Which statement shows granule pruning detail?**
A. `EXPLAIN AST`.  B. **`EXPLAIN indexes = 1`.**  C. `SHOW CREATE TABLE`.  D. `OPTIMIZE`.
**Answer: B.**

**Q2. `optimize_read_in_order` helps when …**
A. the query has no `ORDER BY`.  B. **the `ORDER BY` matches the table's sort key.**  C. `SELECT *` is used.
D. a join is present.
**Answer: B.**

**Q3. What does `max_bytes_before_external_group_by` control?**
A. Number of threads.  B. **Spilling a large `GROUP BY` to disk before it OOMs.**  C. Join order.
D. Compression level.
**Answer: B.**

**Q4. Which reduces I/O the most for a selective filter on a small column?**
A. `SELECT *`.  B. **`PREWHERE`.**  C. `FORMAT`.  D. `SETTINGS max_threads`.
**Answer: B.**

**Q5. Which is generally preferable to a join for a pure existence check?**
A. `CROSS JOIN`.  B. **`IN (subquery)`.**  C. `FULL JOIN`.  D. `arrayJoin`.
**Answer: B.**

**Q6. `max_threads` controls …**
A. partitions read.  B. **the maximum number of query-processing threads.**  C. compression.  D. join algorithm.
**Answer: B.**

**Q7. Which system table reveals per-query read rows/bytes and duration?**
A. `system.tables`.  B. **`system.query_log`.**  C. `system.parts`.  D. `system.metrics`.
**Answer: B.**

**Q8. Why avoid `SELECT *`?**
A. It errors.  B. **It reads every column, increasing I/O.**  C. It disables the primary key.  D. It sorts rows.
**Answer: B.**

## 8. References

- [EXPLAIN](https://clickhouse.com/docs/en/sql-reference/statements/explain)
- [Query optimization (official guide)](https://clickhouse.com/resources/engineering/clickhouse-query-optimisation-definitive-guide)
- [Settings](https://clickhouse.com/docs/en/operations/settings/settings)
- See also: [Primary Key & ORDER BY](../04-schema-design/01-primary-key-and-order-by.md) · [SELECT Fundamentals](01-select-fundamentals.md)
