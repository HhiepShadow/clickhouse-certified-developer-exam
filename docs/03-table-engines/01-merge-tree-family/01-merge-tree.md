# MergeTree — the Base Engine

> Module: 03-table-engines | Difficulty: Beginner | Exam weight: High

## 1. Concept

`MergeTree` is the foundation of every other engine in the family. It defines the storage contract
that all variants reuse:

- **Immutable parts.** Each `INSERT` creates one or more new *data parts* on disk. An existing part
  is **never modified in place**; instead, ClickHouse periodically combines smaller parts into
  larger ones (**background merges**). Merges are the only way data layout changes.
- **Column-oriented storage.** Within a part, every column is stored in its own file (`.bin`) plus a
  compressed size file (`.mrk` marks). A query reads only the columns it needs.
- **Sorted by `ORDER BY`.** Rows in each part are sorted by the sort key, which makes range
  filtering and prefix lookups fast.
- **Sparse primary index.** The index stores one entry per **granule** (default `index_granularity
  = 8192` rows), not per row. This is why ClickHouse scans are cheap even on billions of rows: it
  locates the granules that can match and skips the rest.
- **Partitions.** `PARTITION BY` groups rows into directories. Parts only merge **within** the same
  partition, and `DROP PARTITION` deletes a whole partition cheaply.

Query results from a plain `MergeTree` are deterministic (it never rewrites values), so `FINAL` is
not needed. The variants in the next five files do rewrite values — that is where `FINAL` matters.

## 2. Syntax & Key APIs

```sql
CREATE TABLE [IF NOT EXISTS] [db.]table_name
(
    column1 type1,
    column2 type2,
    ...
)
ENGINE = MergeTree
[PARTITION BY expr]
[ORDER BY expr | tuple()]
[PRIMARY KEY expr]
[SAMPLE BY expr]
[TTL expr [DELETE|TO DISK|TO VOLUME|GROUP BY ...], ...]
[SETTINGS index_granularity = 8192, ...]
```

Key rules:

- `ORDER BY` is **mandatory** (use `ORDER BY tuple()` for an unordered table).
- If `PRIMARY KEY` is omitted it **defaults to `ORDER BY`**. When both are given, `PRIMARY KEY`
  must be a **prefix** of `ORDER BY`.
- `ORDER BY` is the sort key and the key used for de-duplication/aggregation by the variants.
- Inspect the result of the layout with `system.parts` and `EXPLAIN indexes = 1`.

Useful system queries:

```sql
-- Parts, rows and size per part
SELECT partition, name, rows, bytes_on_disk, part_type
FROM system.parts
WHERE active AND database = currentDatabase() AND table = 'orders'
ORDER BY partition, name;

-- The stored CREATE statement
SHOW CREATE TABLE orders;

-- Will the primary index prune granules?
EXPLAIN indexes = 1
SELECT * FROM orders WHERE city = 'Ha Noi';
```

## 3. Worked Examples

### 3.1 Create a partitioned, sorted table

```sql
CREATE TABLE orders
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
ORDER BY (city, product, order_time)
SETTINGS index_granularity = 8192;
```

Load the sample data:

```sql
INSERT INTO orders
SELECT * FROM file('don_hang.csv', 'CSVWithNames',
    'order_id UInt32, order_time DateTime, city LowCardinality(String),
     product LowCardinality(String), quantity UInt8, unit_price UInt32');
```

### 3.2 Observe parts grow, then merge

```sql
-- Two separate inserts => at least two parts
INSERT INTO orders VALUES (1001, '2026-02-01 09:00:00', 'Ha Noi', 'Banh mi', 2, 25000);
INSERT INTO orders VALUES (1002, '2026-02-01 09:05:00', 'Ha Noi', 'Ca phe',  1, 35000);

SELECT count() AS parts, sum(rows) AS rows FROM system.parts
WHERE active AND table = 'orders';

-- Force a merge of the whole table
OPTIMIZE TABLE orders FINAL;

SELECT count() AS parts, sum(rows) AS rows FROM system.parts
WHERE active AND table = 'orders';
```

### 3.3 Sparse index pruning

```sql
EXPLAIN indexes = 1
SELECT * FROM orders WHERE city = 'TP HCM' ORDER BY order_time;
-- The "PrimaryKey" section shows Granules: N/M -> only matching granules are read.
```

### 3.4 Partition pruning

```sql
-- Only the 2026-01 partition directory is touched
SELECT count() FROM orders WHERE order_time >= '2026-01-01' AND order_time < '2026-02-01';
```

## 4. Tips & Tricks

- **`ORDER BY` left-to-right = filter priority.** Put the columns you filter on most (highest
  selectivity first) at the front of the key; the index only helps left-prefix matches.
- **Don't sort by a high-cardinality column first** unless you always filter on it; a leading
  `user_id`-style key makes range scans on other columns impossible.
- **Partition granularity:** aim for hundreds to a few thousand parts total. `toYYYYMM` is usually
  right; `toDate` or `toYYYYMMDD` can explode the part count.
- **`ORDER BY tuple()`** is valid for "I never filter, just append" tables.
- Add a coarse `PRIMARY KEY` different from `ORDER BY` only when you understand prefix rules.
- `OPTIMIZE ... FINAL` is a debugging tool; overusing it in production causes huge write
  amplification.

## 5. Common Pitfalls (Exam Traps)

- **`ORDER BY` is not just display order.** It defines the on-disk index; a wrong key silently
  degrades every query.
- **`PRIMARY KEY` must be a prefix of `ORDER BY`.** `ORDER BY (a,b)` + `PRIMARY KEY (b)` is invalid.
- **You cannot change `ORDER BY` or `PRIMARY KEY` after creation** without recreating the table.
- **Many tiny parts ⇔ bad.** Frequent single-row inserts create many parts; use batching or a
  `Buffer` table.
- **Parts only merge inside a partition** — a partition key with thousands of values prevents
  effective merging.
- **`TRUNCATE` / `DROP PARTITION` are cheap; `ALTER ... DELETE` (mutation) is expensive** and
  rewrites parts.

## 6. Hands-on Lab

Using `clickhouse_connect` and `don_hang.csv`:

1. Create the `orders` table as in §3.1 (partition by month, order by city/product/time).
2. Bulk-load `don_hang.csv`.
3. Run three separate single-row `INSERT`s, then count parts in `system.parts`.
4. Run `OPTIMIZE TABLE orders FINAL` and confirm the part count dropped.
5. Use `EXPLAIN indexes = 1` on a `WHERE city = '...'` query and confirm granule pruning.
6. Compare `EXPLAIN indexes = 1` for `WHERE city = '...'` vs `WHERE product = '...'` (only `city`
   is a leading key column — explain the difference).

```python
import clickhouse_connect, os
from dotenv import load_dotenv
load_dotenv()
client = clickhouse_connect.get_client(
    host=os.getenv("HOST"), user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"), secure=True)

client.command("""CREATE TABLE IF NOT EXISTS orders
(order_id UInt32, order_time DateTime, city LowCardinality(String),
 product LowCardinality(String), quantity UInt8, unit_price UInt32)
ENGINE = MergeTree PARTITION BY toYYYYMM(order_time)
ORDER BY (city, product, order_time)""")

client.command("""INSERT INTO orders
SELECT * FROM file('don_hang.csv','CSVWithNames',
 'order_id UInt32, order_time DateTime, city LowCardinality(String),
  product LowCardinality(String), quantity UInt8, unit_price UInt32')""")

print(client.query("SELECT count(), uniqExact(city) FROM orders").result_set)
```

## 7. Practice Exam Questions (with answers)

> **These are original, exam-style questions** calibrated to the ClickHouse Certified Developer
> knowledge domains. They are not leaked or official exam content.

**Q1.** A table is `ENGINE = MergeTree ORDER BY (city)` with no explicit `PRIMARY KEY`. What is the
primary key?
**A.** `(city)` — when omitted, `PRIMARY KEY` defaults to `ORDER BY`.

**Q2.** Which statement about a plain `MergeTree` table is TRUE?
**A.** Background merges only combine parts; they never change the logical set of rows. Row values
are never rewritten, so `SELECT` and `SELECT ... FINAL` return the same rows.

**Q3.** You create `ENGINE = MergeTree ORDER BY (a, b) PRIMARY KEY (b)`. What happens?
**A.** The statement fails: the primary key must be a prefix of the sorting key.

**Q4.** What does `index_granularity = 8192` mean?
**A.** The sparse primary index stores roughly one mark per 8192 rows, so the primary index is tiny
relative to the data and is used to skip whole granules.

**Q5.** An application inserts one row per second into a `MergeTree` table. What is the main risk?
**A.** Part explosion (many tiny parts), which increases merge pressure and metadata overhead.
Mitigation: batch inserts or an intermediate `Buffer` table.

**Q6.** After `OPTIMIZE TABLE t FINAL`, how many active parts will the affected partition have (for a
plain MergeTree, absent concurrent inserts)?
**A.** One per partition (merges are per-partition).

**Q7.** Does `PARTITION BY toYYYYMM(order_time)` affect query correctness?
**A.** No — partitioning is a physical layout optimisation for pruning and cheap partition drops;
it does not change which rows match a query.

**Q8.** Which key would best serve a workload that filters almost always by `product` and then
`city`? `ORDER BY (city, product)` or `ORDER BY (product, city)`?
**A.** `ORDER BY (product, city)`: the most frequently filtered column should lead the sort key so
the sparse index can prune.

## 8. References

- ClickHouse docs — MergeTree engine: <https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/mergetree>
- ClickHouse docs — MergeTree settings (`index_granularity`, `min_bytes_for_wide_part`):
  <https://clickhouse.com/docs/en/operations/settings/merge-tree-settings>
- ClickHouse docs — `system.parts`: <https://clickhouse.com/docs/en/operations/system-tables/parts>
- Module sibling: [02-replacing-merge-tree](02-replacing-merge-tree.md)
