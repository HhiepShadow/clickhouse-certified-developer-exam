# Primary Key & ORDER BY

> Module: 04-schema-design | Difficulty: Intermediate–Advanced | Exam weight: High

## 1. Concept

In ClickHouse the `ORDER BY` clause of a `MergeTree` table is the **sorting key**. It controls two things:

1. The physical order of rows **within each data part** on disk.
2. The layout of the **sparse primary index** that lets queries skip data.

Unlike a row-store, ClickHouse does **not** maintain a per-row B-tree index. Instead it keeps one index entry
per block of rows, making the index tiny and fully cacheable in memory.

### The sparse primary index

- Rows are grouped into **granules** of `index_granularity` rows (default **8192**).
- For each granule, exactly **one mark** is written: the primary-key column values of the granule's **first** row.
- Marks for a part are loaded into memory. One entry per 8192 rows keeps the index small even for billions of rows.
- A query that filters on the **first column(s)** of the sorting key binary-searches the marks to find the
  candidate range of granules, then skips every granule outside it.

Granularity and the number of marks are related by:

```
number_of_marks ≈ number_of_rows / index_granularity
```

### PRIMARY KEY vs ORDER BY

- `ORDER BY` (the sorting key) is **required** for `MergeTree` tables and defines the on-disk order.
- `PRIMARY KEY` is **optional**. If omitted, the primary key equals the sorting key.
- If specified, the primary key **must be a prefix** of the sorting key. This lets you keep a *smaller* index
  (fewer columns / less memory) than the full sort order while still sorting by more columns on disk.

## 2. Syntax & Key APIs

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
ORDER BY (city, product, order_time);
```

Primary key shorter than the sort key:

```sql
ORDER BY (city, product, order_time)
PRIMARY KEY city;         -- smaller index, rows still sorted by all three columns
```

Changing granularity (a table setting):

```sql
ENGINE = MergeTree
ORDER BY (city, order_time)
SETTINGS index_granularity = 8192;   -- default; larger => fewer marks, coarser pruning
```

Introspect the index and marks:

```sql
SELECT primary_key, index_granularity
FROM system.tables
WHERE name = 'don_hang';

SELECT name, rows, marks, primary_key_bytes_in_memory
FROM system.parts
WHERE table = 'don_hang' AND active;
```

## 3. Worked Examples

### 3.1 Query that uses the index

Because `city` is the first sort column, ClickHouse can binary-search the marks:

```sql
SELECT count()
FROM don_hang
WHERE city = 'Ha Noi';
```

`EXPLAIN` reveals how many granules were selected:

```sql
EXPLAIN indexes = 1
SELECT count() FROM don_hang WHERE city = 'Ha Noi';
```

### 3.2 Query that cannot use the index

`product` is not a prefix of the sort key, so the engine must read every granule (then filter):

```sql
SELECT count() FROM don_hang WHERE product = 'Ca phe';   -- no index pruning
```

### 3.3 Order columns by ascending cardinality

ClickHouse's own guidance is to order key columns by **cardinality in ascending order** (lowest first).
The first column benefits from binary search regardless of its cardinality, but the **generic exclusion
search** on later columns works best when the predecessor column has low cardinality. Ordering ascending also
improves compression.

For `don_hang`, `city` (3 values) is lower cardinality than `product` (~4 values) which is far lower than
`order_time` (near-unique), so `(city, product, order_time)` is a sound ordering.

### 3.4 Optimising a group-by

If queries frequently group by `city`, putting `city` first also lets ClickHouse read pre-sorted runs and
reduce aggregation work. Match the sort key to the dominant `WHERE` + `GROUP BY` pattern.

## 4. Tips & Tricks

- Put the **most frequently filtered** columns first, then order those by **ascending cardinality**.
- Keep the primary key **narrow** (a few columns). Wide keys cost memory and slow every insert.
- A high-cardinality column (e.g. `order_id`) rarely helps as a leading key column for range pruning.
- Combine a time column into the key for time-series filters (`WHERE order_time >= ...`).
- `LowCardinality` columns are cheap to store but still count as ordinary key columns for the index.
- Use `PRIMARY KEY` explicitly only when you want a shorter index than the full sort key.

## 5. Common Pitfalls (Exam Traps)

- **Trap:** "The primary key creates a unique constraint." False — ClickHouse enforces **no** uniqueness.
- **Trap:** assuming you must declare `PRIMARY KEY`. `ORDER BY` alone is enough; the PK defaults to it.
- **Trap:** declaring a `PRIMARY KEY` that is **not a prefix** of `ORDER BY` — this is rejected.
- **Trap:** filtering on a non-leading key column and expecting index pruning. Only a **prefix** prunes.
- **Trap:** putting the highest-cardinality column first "because it's the id". This defeats the exclusion search.
- **Trap:** confusing `index_granularity` (rows per granule, default 8192) with a per-row index.

## 6. Hands-on Lab

```sql
-- 1. Load the dataset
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
ORDER BY (city, product, order_time);

INSERT INTO don_hang
SELECT order_id, order_time, city, product, quantity, unit_price
FROM file('don_hang.csv', 'CSVWithNames',
          'order_id UInt32, order_time DateTime, city String, product String, quantity UInt8, unit_price UInt32');

-- 2. Inspect the index
SELECT name, rows, marks, primary_key_bytes_in_memory
FROM system.parts WHERE table = 'don_hang' AND active;

-- 3. Compare pruning for a leading vs non-leading filter
EXPLAIN indexes = 1 SELECT count() FROM don_hang WHERE city = 'Ha Noi';
EXPLAIN indexes = 1 SELECT count() FROM don_hang WHERE product = 'Ca phe';
```

Read the `EXPLAIN indexes = 1` output: the leading-column query shows `Granules: X/Y` with a small `X`; the
non-leading-column query selects all granules.

## 7. Practice Exam Questions (with answers)

> Exam-style questions written for study — not leaked or official exam content.

**Q1. What is the default `index_granularity` in ClickHouse?**
A. 1024  B. 4096  C. **8192**  D. 65536
**Answer: C.** One mark per 8192 rows by default.

**Q2. Which statement about `ORDER BY` and `PRIMARY KEY` is true?**
A. `ORDER BY` is optional.  B. `PRIMARY KEY` must contain `ORDER BY`.
C. **The primary key defaults to the full sorting key and must be its prefix.**  D. They are unrelated.
**Answer: C.**

**Q3. Where does `MergeTree` store the values used by the sparse primary index?**
A. In a per-row B-tree.  B. **One mark per granule, loaded into memory.**  C. On disk per row.
D. In a skip index.
**Answer: B.**

**Q4. Given `ORDER BY (a, b, c)`, which predicate can use index pruning?**
A. `WHERE b = 1`  B. `WHERE c = 1`  C. **`WHERE a = 1`**  D. `WHERE b = 1 AND c = 1`
**Answer: C.** Only a prefix (`a`, or `a AND b`) prunes.

**Q5. ClickHouse recommends ordering primary-key columns by …**
A. descending cardinality.  B. **ascending cardinality.**  C. insertion order.  D. alphabetical order.
**Answer: B.** Ascending cardinality helps the generic exclusion search and compression.

**Q6. You run `WHERE product = 'Ca phe'` with `ORDER BY (city, product)`. What happens?**
A. The query fails.  B. Full index pruning.  C. **All granules are read, then filtered.**
D. Only the product granule is read.
**Answer: C.** A non-leading column cannot be pruned by the primary index.

**Q7. What does a larger `index_granularity` imply?**
A. **Fewer marks (smaller index) with coarser pruning.**  B. More marks, finer pruning.
C. No effect.  D. It disables the index.
**Answer: A.**

**Q8. Which columns make the *worst* leading primary-key column?**
A. `city` (3 values).  B. a date.  C. **`order_id` (unique per row).**  D. a boolean flag.
**Answer: C.** Near-unique leading columns give poor range pruning and poor compression.

## 8. References

- [MergeTree — ORDER BY / primary key](https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/mergetree)
- [A practical introduction to sparse primary indexes](https://clickhouse.com/docs/en/guides/best-practices/sparse-primary-indexes)
- See also: [Partitioning](02-partitioning.md) · [Skip Indexes](03-skip-indexes.md) · [Query Optimization](../05-querying/09-query-optimization.md)
