# Marks and Granules

> Module: 08-internals-and-optimization | Difficulty: Intermediate | Exam weight: High

## 1. Concept

Because parts are sorted by `ORDER BY`, ClickHouse can **skip** rows that cannot match a query — without reading them.
The mechanism rests on three interlocking ideas:

- **Granule** — a fixed-size group of consecutive rows inside a part. Its size is `index_granularity` (default **`8192`**).
- **Mark** — a pointer into the compressed column file that says "the granule starting here begins at this offset". Marks live in `.mrk2` (wide parts) / `.mrk` (older) / `.cmrk` (compact parts) files, one file per column.
- **Sparse primary index** — because parts are sorted by the primary key, ClickHouse stores **one index entry per granule** (the key value of its *first* row), not one per row. This is why the index is "sparse" and tiny enough to stay in memory.

Query time, the server compares the query predicate against the sparse index, finds the *range of granules* whose `[min, max]` key span can match, and reads **only** those granules. This is **primary-key (granule) pruning** — the most important optimization in ClickHouse.

An optional **minmax index** (`minmax_<column>.idx`) stores per-granule min/max for columns *not* in the primary key, enabling the same skipping for them.

## 2. Syntax & Key APIs

```sql
-- index_granularity controls rows per granule; primary key defaults to ORDER BY.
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
ORDER BY (city, order_time)         -- sparse primary index over these columns
SETTINGS index_granularity = 8192;  -- rows per granule

-- Add a minmax skip index so granule skipping also works on a non-key column.
ALTER TABLE don_hang
    ADD INDEX idx_price unit_price TYPE minmax GRANULARITY 1;

-- Build the index for already-written parts.
ALTER TABLE don_hang MATERIALIZE INDEX idx_price;
```

```sql
-- Granule count vs row count: proves the index is sparse (1 entry per 8192 rows).
SELECT
    name,
    rows,
    marks,                                 -- ~ marks == granules + 1
    round(rows / marks) AS rows_per_granule
FROM system.parts
WHERE table = 'don_hang' AND active
ORDER BY rows DESC
LIMIT 5;
```

```sql
-- Per-column mark/compression stats (marks, bytes, codec).
SELECT
    column,
    sum(column_marks)  AS marks,
    sum(column_bytes)  AS bytes,
    any(serialization_kind) AS ser
FROM system.parts_columns
WHERE table = 'don_hang' AND active
GROUP BY column
ORDER BY bytes DESC;
```

## 3. Worked Examples

### 3.1 Watching granule pruning

Given `ORDER BY (city, order_time)`, a filter on the **leading** key column prunes aggressively.

```sql
-- Reads only granules whose city == 'Ha Noi'.
SELECT count() FROM don_hang WHERE city = 'Ha Noi';
-- Inspect rows actually read:
SELECT read_rows, read_bytes FROM system.query_log
WHERE type = 'Query' AND query ILIKE '%city = ''Ha Noi''%'
ORDER BY event_time DESC LIMIT 1;
```

A filter on a **non-leading** column (e.g. `product`) cannot prune by the primary index; it reads all granules (a minmax/granularity index or projection can help).

### 3.2 PROVE it with EXPLAIN

```sql
EXPLAIN indexes = 1
SELECT count() FROM don_hang WHERE city = 'Ha Noi';
```

The output includes an `Indexes:` section showing `PrimaryKey` / `MinMax` conditions and `Granules: N/M` — the number of granules selected out of the total. **`N/M` is your pruning ratio.**

### 3.3 The physical files of one part

```sql
SELECT name, files, formatReadableSize(bytes_on_disk) AS size
FROM system.parts
WHERE table = 'don_hang' AND active
ORDER BY bytes_on_disk DESC LIMIT 1;
```

Inside a wide part directory you will find, per column: `<col>.bin` (compressed data) and `<col>.mrk2` (marks). Table-level files are `primary.idx` (sparse index), `count.txt`, `columns.txt`, `checksums.txt`, and any `minmax_*.idx`.

## 4. Tips & Tricks

- **Put selective, frequently-filtered columns first** in `ORDER BY`. Pruning works on the leading key prefix, so `ORDER BY (city, order_time)` makes `city` cheap and `order_time` cheap *within* a city.
- **One primary index entry per granule** is why the index fits in memory even for billions of rows. Smaller `index_granularity` = finer pruning but a bigger index and more marks; `8192` is a good default.
- **`GRANULARITY n` on a skip index** means the index stores one entry per `n` granules (coarser, smaller index). Typical values: `1`, `4`, `8`.
- **`optimize_read_in_order`** lets a query exploit the physical sort order to avoid sorting (e.g. `ORDER BY order_time LIMIT 10`).
- **Adaptive granularity**: in wide parts, granule boundaries are recorded in `.mrk2` and the effective size can adapt; the nominal size is still `index_granularity`.

## 5. Common Pitfalls (Exam Traps)

- **"The primary index has one entry per row."** No — it is **sparse**: one entry **per granule** (`rows / index_granularity` entries). This is *the* classic exam trap.
- **Confusing `ORDER BY` with a B-tree PK.** ClickHouse's PK does not enforce uniqueness and does not point to rows; it points to **granules**.
- **Filtering on a non-prefix key column does not prune** the primary index. `ORDER BY (a, b)` helps `a` fully and `b` only within equal `a`.
- **`marks` ≈ granules + 1**, not granule count — the extra mark is the end sentinel. Don't be thrown by off-by-one.
- **Minmax index needs matching selectivity.** A minmax index over a column whose values are randomly ordered (not correlated with `ORDER BY`) buys little.
- **`index_granularity` too small** explodes the number of marks and index size. Very large values lose pruning precision.

## 6. Hands-on Lab

Goal: measure granule pruning on `don_hang`.

```python
# lab_08_02.py — requires clickhouse_connect and .env.
import os, clickhouse_connect
from dotenv import load_dotenv
load_dotenv()

client = clickhouse_connect.get_client(
    host=os.getenv("HOST"), user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"), secure=True,
)

# 1. Make sure we have a realistic table (skip if it already exists).
client.command("""
CREATE TABLE IF NOT EXISTS don_hang
(order_id UInt32, order_time DateTime, city LowCardinality(String),
 product LowCardinality(String), quantity UInt8, unit_price UInt32)
ENGINE = MergeTree
PARTITION BY toYYYYMM(order_time)
ORDER BY (city, order_time)
SETTINGS index_granularity = 8192
""")

# 2. Ask the planner how many granules a lead-key filter needs.
plan = client.query("EXPLAIN indexes = 1 "
                    "SELECT count() FROM don_hang WHERE city = 'Ha Noi'")
print("\n".join(r[0] for r in plan.result_set))

# 3. Compare with a non-leading key column.
plan2 = client.query("EXPLAIN indexes = 1 "
                     "SELECT count() FROM don_hang WHERE product = 'Banh mi'")
print("\n".join(r[0] for r in plan2.result_set))
```

**Expected result:** the `city` filter shows far fewer selected granules than the `product` filter — visible proof of prefix pruning.

## 7. Practice Exam Questions (with answers)

> ⚠️ Original, exam-style questions — not leaked exam content.

**Q1.** How many entries does the sparse primary index hold for a part with 1 000 000 rows and `index_granularity = 8192`?
**Answer:** ≈ `ceil(1 000 000 / 8192)` ≈ **123** entries (one per granule).

**Q2.** What is stored in a mark?
A. The full row of the first granule row.
B. A pointer (file offset) into the column's compressed data for a granule.
C. A copy of the primary key values.
D. The compression codec.
**Answer: B.** Marks map granules to byte offsets in `.bin` (recorded in `.mrk2`/`.mrk`/`.cmrk`).

**Q3.** Which `ORDER BY` best supports frequent `WHERE city = ? AND order_time >= ?` plus rare `product = ?`?
A. `ORDER BY (product, city, order_time)`
B. `ORDER BY (city, order_time)`
C. `ORDER BY order_id`
D. `ORDER BY (order_time, product)`
**Answer: B.** It covers the common prefix `city` then the range on `order_time`.

**Q4.** What does `EXPLAIN indexes = 1` add to the plan?
**Answer:** An `Indexes:` section showing which primary-key/minmax/skip-index granules are selected (e.g. `Granules: 12/123`).

**Q5.** A `LowCardinality` column is placed as the **second** column of a two-column `ORDER BY`. Will a filter on it use the primary index?
**Answer:** Only **partially** — pruning on the second column applies **within** granules matching the first column; it is not a global prune.

**Q6.** What is the default `index_granularity`?
**Answer:** `8192`.

**Q7.** Which file holds the sparse primary index of a part?
**Answer:** `primary.idx`.

**Q8.** Why can a minmax index help when the primary index cannot?
**Answer:** It stores per-granule min/max for a column **not** in the sorting key, so predicates on that column can still skip non-matching granules.

## 8. References

- [ClickHouse docs — MergeTree primary index & granules](https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/mergetree#primary-keys-and-indexes-in-queries)
- [ClickHouse docs — skip indexes](https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/mergetree#table_engine-mergetree-data_skipping-indexes)
- [ClickHouse docs — system.parts_columns](https://clickhouse.com/docs/en/operations/system-tables/parts_columns)
- Related: [01-parts-and-merges.md](01-parts-and-merges.md), [04-profiling-and-performance.md](04-profiling-and-performance.md)

---

← Prev: [01 — Parts and Merges](01-parts-and-merges.md) · [Module 08 index](README.md) · Next: [03 — Query Execution Pipeline](03-query-execution-pipeline.md) →
