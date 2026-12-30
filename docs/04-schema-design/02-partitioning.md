# Partitioning

> Module: 04-schema-design | Difficulty: Intermediate | Exam weight: High

## 1. Concept

`PARTITION BY` splits a table into independent **partitions**. Each partition is a logical directory that holds
its own set of **data parts**, sorted by the table's `ORDER BY`. Partitioning is orthogonal to sorting:
`ORDER BY` orders rows *within* a part, `PARTITION BY` groups parts into coarse buckets.

Two benefits:

1. **Partition pruning** — a `WHERE` clause on the partition expression lets ClickHouse skip entire partitions.
2. **Data lifecycle** — you can `DROP`/`DETACH`/`ATTACH`/move a whole partition cheaply (e.g. drop last month).

Partitioning is usually done on a **coarse time bucket** such as a month. A part belongs to exactly one
partition; a partition may contain many parts.

### Why not over-partition

Every partition multiplies the number of active parts and the merge load. Partitioning by day (or by a
high-cardinality expression) creates an explosion of partitions → "**Too many parts**" errors, slow inserts,
and memory pressure. The engine even has guards: `parts_to_delay_insert` and `parts_to_throw_insert`.

Rule of thumb: keep the **number of partitions low** (hundreds, not millions) and the number of parts per
partition small. Prefer months over days for multi-year datasets.

## 2. Syntax & Key APIs

Inline (recommended for new tables):

```sql
CREATE TABLE don_hang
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
ORDER BY (city, product, order_time);
```

Composite partition key (tuple):

```sql
PARTITION BY (toYYYYMM(order_time), city)
```

Partition operations:

```sql
ALTER TABLE don_hang DROP PARTITION '202601';         -- delete a partition
ALTER TABLE don_hang DETACH PARTITION '202601';       -- move aside (re-attachable)
ALTER TABLE don_hang ATTACH PARTITION '202601';       -- move back
ALTER TABLE don_hang FREEZE PARTITION '202601';       -- snapshot for backup
```

Inspect partitions and parts:

```sql
SELECT partition, count() AS parts, sum(rows) AS rows,
       formatReadableSize(sum(bytes_on_disk)) AS size
FROM system.parts
WHERE table = 'don_hang' AND active
GROUP BY partition
ORDER BY partition;

SELECT database, table, partition, name, rows, bytes_on_disk, marks
FROM system.parts
WHERE table = 'don_hang' AND active;
```

## 3. Worked Examples

### 3.1 Partition pruning

```sql
SELECT city, sum(quantity * unit_price) AS revenue
FROM don_hang
WHERE order_time >= '2026-01-01' AND order_time < '2026-02-01'
GROUP BY city;
```

Because the filter is on `order_time` (the partition expression column), ClickHouse reads only the `202601`
partition. Confirm with:

```sql
EXPLAIN indexes = 1
SELECT count() FROM don_hang WHERE toYYYYMM(order_time) = 202601;
```

### 3.2 Filtering that does NOT prune

```sql
SELECT count() FROM don_hang WHERE city = 'Ha Noi';   -- city is not the partition key: no partition pruning
```

### 3.3 Cheap lifecycle management

```sql
ALTER TABLE don_hang DROP PARTITION '202512';  -- instantly removes a whole month, no per-row delete
```

### 3.4 Watching part growth

Too many partitions show up immediately:

```sql
SELECT count(DISTINCT partition) AS partitions, count() AS active_parts
FROM system.parts WHERE table = 'don_hang' AND active;
```

## 4. Tips & Tricks

- Use `toYYYYMM(date_column)` for monthly partitions; it matches the common "last month / this month" filters.
- Only add a column to the partition key if queries filter on it (to get pruning) or you manage its lifecycle.
- Partition count should stay in the **hundreds**. Re-partition (or use `TTL`) instead of going to days.
- `system.parts` with `active = 1` shows the current parts; drop/merge artifacts are inactive.
- You can name partitions explicitly with `PARTITION ID '202601'` and `PARTITION BY` expressions that return strings.
- Partitions are independent — merges never cross partition boundaries.

## 5. Common Pitfalls (Exam Traps)

- **Trap:** thinking partitioning speeds up a filter on a **non-partition** column. It only prunes via the partition key.
- **Trap:** partitioning by day "for granularity" on a large table → **too many parts**, insert failures.
- **Trap:** partitioning by `order_id` or another high-cardinality column — a partition per value is catastrophic.
- **Trap:** confusing *partition* with *part*. One partition holds many parts; `system.parts` lists parts.
- **Trap:** assuming `PARTITION BY` affects row order — it does not; `ORDER BY` does.
- **Trap:** forgetting partitioning adds **insert-time** metadata overhead and merge pressure.

## 6. Hands-on Lab

```sql
-- 1. Create a partitioned table and load one month (Jan 2026)
CREATE TABLE don_hang_part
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
ORDER BY (city, product, order_time);

INSERT INTO don_hang_part
SELECT order_id, order_time, city, product, quantity, unit_price
FROM file('don_hang.csv', 'CSVWithNames',
          'order_id UInt32, order_time DateTime, city String, product String, quantity UInt8, unit_price UInt32');

-- 2. Observe the partition
SELECT partition, count() AS parts, sum(rows) AS rows FROM system.parts
WHERE table = 'don_hang_part' AND active GROUP BY partition;

-- 3. Demonstrate pruning
EXPLAIN indexes = 1 SELECT count() FROM don_hang_part
WHERE toYYYYMM(order_time) = 202601;

-- 4. Demonstrate an instant drop
ALTER TABLE don_hang_part DROP PARTITION '202601';
```

## 7. Practice Exam Questions (with answers)

> Exam-style questions written for study — not leaked or official exam content.

**Q1. What is the main purpose of `PARTITION BY`?**
A. Enforce uniqueness.  B. **Coarse-grained pruning and lifecycle management.**  C. Row ordering.
D. Compression.
**Answer: B.**

**Q2. Which expression is the common choice for time-series partitions?**
A. `order_id`  B. `city`  C. **`toYYYYMM(order_time)`**  D. `rand()`
**Answer: C.**

**Q3. Why is partitioning a big table by day risky?**
A. It disables the primary index.  B. **It creates too many parts → "Too many parts" errors.**
C. It breaks `ORDER BY`.  D. It is not supported.
**Answer: B.**

**Q4. Which column-level filter enables partition pruning?**
A. A non-key column.  B. **The column(s) in the partition expression.**  C. Any `String`.  D. `ORDER BY`'s last column.
**Answer: B.**

**Q5. Which is the cheapest way to delete a whole month of data?**
A. `DELETE FROM ... WHERE ...`  B. `ALTER TABLE ... DELETE ...`  C. **`ALTER TABLE ... DROP PARTITION '202601'`**
D. `TRUNCATE`.
**Answer: C.** Dropping a partition is metadata-only.

**Q6. What is the relationship between partitions and parts?**
A. 1 part = 1 partition.  B. **A partition contains one or more parts.**  C. Parts contain partitions.
D. They are unrelated.
**Answer: B.**

**Q7. Which system table lists parts and their partitions?**
A. `system.tables`  B. `system.columns`  C. **`system.parts`**  D. `system.metrics`
**Answer: C.**

**Q8. `PARTITION BY (toYYYYMM(order_time), city)` — what does this trade off?**
A. Nothing.  B. **More partitions (finer pruning) for higher part/merge overhead.**  C. Less compression.
D. Slower reads but instant drops.
**Answer: B.**

## 8. References

- [Custom partitioning key](https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/custom-partitioning-key)
- [MergeTree](https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/mergetree)
- See also: [Primary Key & ORDER BY](01-primary-key-and-order-by.md) · [Materialized Views](06-materialized-views.md)
