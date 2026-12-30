# Skip Indexes

> Module: 04-schema-design | Difficulty: Advanced | Exam weight: High

## 1. Concept

A **data skipping index** (secondary index) helps ClickHouse skip granules for columns that are **not** a prefix
of the primary key — filters the sparse primary index cannot prune. Skip indexes do not locate rows; they answer
"can this block of granules *possibly* match?" and skip the block when the answer is "no".

How they prune:

- The index stores a small summary **per group of `GRANULARITY` granules** (an "index block").
- At query time ClickHouse evaluates the predicate against each summary; if the summary proves no match, the
  whole index block (all `GRANULARITY` granules) is skipped.

Because they are coarse and (for bloom filters) probabilistic, they **reduce** but never guarantee I/O. They add
CPU/storage cost at insert time, so only add them where a real predicate benefits.

### Types

| Type | Stores per index block | Best for |
| --- | --- | --- |
| `minmax` | min & max of the column | range filters (`>`, `<`, `BETWEEN`) on loosely-correlated data |
| `set(N)` | up to N distinct values | equality/`IN` on low-moderate cardinality columns |
| `bloom_filter([p])` | bloom filter of values | equality/`IN` on high-cardinality columns (don't combine with `set`) |
| `tokenbf_v1(...)` | bloom filter of **tokens** | word / token equality & `IN` on text |
| `ngrambf_v1(...)` | bloom filter of n-grams | `LIKE '%substr%'` substring search |
| `text` | inverted index | tokenized + substring search (word/`hasToken`, `LIKE`) |

## 2. Syntax & Key APIs

```sql
-- Declared inline at table creation
CREATE TABLE don_hang
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32,
    INDEX idx_product product TYPE bloom_filter(0.01) GRANULARITY 4,
    INDEX idx_city    city    TYPE set(100)          GRANULARITY 4,
    INDEX idx_price   unit_price TYPE minmax         GRANULARITY 4
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(order_time)
ORDER BY (order_time);
```

Added / removed after creation:

```sql
ALTER TABLE don_hang ADD INDEX idx_product product TYPE bloom_filter(0.01) GRANULARITY 4;
ALTER TABLE don_hang MATERIALIZE INDEX idx_product;   -- backfill for existing parts
ALTER TABLE don_hang DROP INDEX idx_product;
```

Parameters:

- `GRANULARITY n` — number of **granules** summarised per index block (not rows). Larger n = smaller index,
  coarser skipping.
- `bloom_filter(p)` — `p` is the false-positive probability (e.g. `0.01`).
- `tokenbf_v1(size_in_bytes, num_hash_functions, random_seed)`.
- `ngrambf_v1(n, size_in_bytes, num_hash_functions, random_seed)`.

Check usage:

```sql
EXPLAIN indexes = 1
SELECT count() FROM don_hang WHERE product = 'Ca phe';
```

## 3. Worked Examples

### 3.1 minmax for a range

`unit_price` is not a key column; a `minmax` index lets range filters skip blocks whose `[min,max]` excludes the range:

```sql
SELECT count() FROM don_hang WHERE unit_price BETWEEN 30000 AND 40000;
```

### 3.2 set for low-cardinality equality

```sql
SELECT count() FROM don_hang WHERE city IN ('Ha Noi', 'Da Nang');
```

### 3.3 bloom_filter for high-cardinality equality

```sql
-- order_id / product-like equality on a column not in the primary key
SELECT count() FROM don_hang WHERE product = 'Tra sua';
```

### 3.4 ngram / token for substring search

```sql
CREATE TABLE logs (ts DateTime, msg String,
    INDEX idx_msg msg TYPE ngrambf_v1(4, 8192, 2, 0) GRANULARITY 4)
ENGINE = MergeTree ORDER BY ts;

SELECT count() FROM logs WHERE msg LIKE '%timeout%';
```

### 3.5 text index (inverted index)

```sql
CREATE TABLE docs (id UInt64, body String,
    INDEX idx_body body TYPE text(tokenizer = 'splitByNonAlpha'))
ENGINE = MergeTree ORDER BY id;

SELECT count() FROM docs WHERE hasToken(body, 'clickhouse');
```

## 4. Tips & Tricks

- Add a skip index only when a **specific predicate** is common and the primary key cannot handle it.
- Use `minmax` when values are **correlated with the sort order** but the column isn't a key prefix.
- Prefer `bloom_filter` over `set(N)` when cardinality is high; `set` can explode with high cardinality.
- `tokenbf_v1` matches whole **tokens** (split on `[A-Za-z0-9_]`); use `ngrambf_v1` for arbitrary substrings.
- `MATERIALIZE INDEX` to build the index for **existing** data; new inserts maintain it automatically.
- Verify benefit with `EXPLAIN indexes = 1` and `system.query_log` before keeping the index.

## 5. Common Pitfalls (Exam Traps)

- **Trap:** expecting `bloom_filter` to be exact. It is **probabilistic** → false positives (no false negatives).
- **Trap:** using `bloom_filter` for `LIKE '%x%'` (substring). Bloom filters index **whole values**; use
  `ngrambf_v1`/`text` / `tokenbf_v1` for text.
- **Trap:** `GRANULARITY` counts **granules**, not rows (default granule = 8192 rows).
- **Trap:** adding many skip indexes "just in case" — they slow inserts and increase storage.
- **Trap:** forgetting `MATERIALIZE INDEX` after `ALTER ... ADD INDEX`, so old parts are unindexed.
- **Trap:** using `set(N)` with a cardinality far above `N`; candidates overflow and pruning degrades.
- **Trap:** a skip index never replaces the primary index for a leading-key-column filter.

## 6. Hands-on Lab

```sql
-- 1. Table with two skip indexes
CREATE TABLE don_hang_skip
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32,
    INDEX idx_product product TYPE bloom_filter(0.01) GRANULARITY 4,
    INDEX idx_price   unit_price TYPE minmax GRANULARITY 4
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(order_time)
ORDER BY (order_time);

INSERT INTO don_hang_skip
SELECT order_id, order_time, city, product, quantity, unit_price
FROM file('don_hang.csv', 'CSVWithNames',
          'order_id UInt32, order_time DateTime, city String, product String, quantity UInt8, unit_price UInt32');

-- 2. Compare pruning with/without the index
EXPLAIN indexes = 1 SELECT count() FROM don_hang_skip WHERE product = 'Ca phe';
EXPLAIN indexes = 1 SELECT count() FROM don_hang_skip WHERE unit_price BETWEEN 30000 AND 40000;

-- 3. Add & backfill a new index
ALTER TABLE don_hang_skip ADD INDEX idx_city city TYPE set(10) GRANULARITY 4;
ALTER TABLE don_hang_skip MATERIALIZE INDEX idx_city;
```

Read the `Skip` section of `EXPLAIN indexes = 1`: it reports how many granules the index skipped.

## 7. Practice Exam Questions (with answers)

> Exam-style questions written for study — not leaked or official exam content.

**Q1. What does `GRANULARITY n` mean in a skip index?**
A. n rows per block.  B. **n granules summarised per index block.**  C. n bytes.  D. n hash functions.
**Answer: B.**

**Q2. Which index suits `WHERE msg LIKE '%error%'`?**
A. `minmax`  B. `set(100)`  C. **`ngrambf_v1(...)` (or a text index)**  D. `bloom_filter`
**Answer: C.** Substring search needs n-grams / text index.

**Q3. Which index is best for equality on a high-cardinality column?**
A. `minmax`  B. **`bloom_filter`**  C. `set(10)`  D. `ngrambf_v1`
**Answer: B.**

**Q4. A bloom-filter skip index can produce …**
A. false negatives only.  B. **false positives (but no false negatives).**  C. exact results.  D. no output.
**Answer: B.**

**Q5. You add a skip index to an existing table. What must you run to index old parts?**
A. `OPTIMIZE TABLE ... FINAL`  B. **`ALTER TABLE ... MATERIALIZE INDEX ...`**  C. `REFRESH`  D. Nothing.
**Answer: B.**

**Q6. When does a skip index replace the primary index?**
A. Always.  B. For the first key column.  C. **Never — it supplements, not replaces.**  D. Only with `minmax`.
**Answer: C.**

**Q7. `tokenbf_v1` splits text into tokens using which rule?**
A. Fixed 3-grams.  B. **Splits on non-alphanumeric characters** (alphanumeric tokens).
C. Lines.  D. Commas only.
**Answer: B.**

**Q8. Which is a real cost of adding skip indexes?**
A. None.  B. **Higher insert CPU and on-disk index size.**  C. Slower `DROP PARTITION`.
D. It disables pruning.
**Answer: B.**

## 8. References

- [Data skipping indexes](https://clickhouse.com/docs/en/optimize/skipping-indexes)
- [Full-text / text indexes](https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/textindexes)
- See also: [Primary Key & ORDER BY](01-primary-key-and-order-by.md) · [Query Optimization](../05-querying/09-query-optimization.md)
