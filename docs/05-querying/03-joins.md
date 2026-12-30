# Joins

> Module: 05-querying | Difficulty: Advanced | Exam weight: High

## 1. Concept

A `JOIN` combines rows from two or more tables on a condition. ClickHouse supports the familiar types
(`INNER`, `LEFT`/`RIGHT`/`FULL OUTER`, `CROSS`) plus specialised **strictness** modifiers (`ANY`, `ALL`, `ASOF`,
`SEMI`, `ANTI`) and several **algorithms** chosen by cost.

Two things make ClickHouse joins different:

1. **The right-hand table is usually loaded into memory** (hash join), so the *smaller* side should be on the
   right (or wrapped in a subquery). Wrong order can blow up memory.
2. **`join_use_nulls`** controls whether unmatched columns are filled with `NULL` (1) or with the column's
   **default value** (0, the default). In default mode a missing `String` becomes `''`, not `NULL`.

### Join types & strictness

- **Type** (which rows survive): `INNER`, `LEFT OUTER`, `RIGHT OUTER`, `FULL OUTER`, `CROSS`.
- **Strictness** (how many matches per key):
  - `ALL` — default; if a key matches several rows, every combination is produced.
  - `ANY` — produce only the **first** match; faster and avoids row multiplication.
  - `ASOF` — nearest-match by an inequality (time-series).
  - `SEMI` — keep left rows that **have** a match (no right columns added).
  - `ANTI` — keep left rows that **have no** match.

Default join is `INNER JOIN` with `ALL` strictness.

### Algorithms

Set via `join_algorithm`:

- `hash` / `parallel_hash` — default for most; builds a hash table of the right side.
- `partial_merge` — sort-merge, for large tables with limited memory.
- `grace_hash` — memory-bounded hash, spills to disk.
- `direct` — used when the right side is already a dictionary-like lookup.
- `full_sorting_merge` — sort-based, for `FULL`/`ASOF`-style.
- `auto` — let the engine choose.

## 2. Syntax & Key APIs

```sql
SELECT o.city, o.product, p.category
FROM don_hang AS o
INNER JOIN products AS p
    ON o.product = p.product;
```

Strictness and `USING`:

```sql
SELECT * FROM don_hang AS o
LEFT ANY JOIN products AS p USING (product);         -- first match only

SELECT * FROM don_hang AS o
LEFT SEMI JOIN products AS p ON o.product = p.product;  -- left rows with a match

SELECT * FROM don_hang AS o
LEFT ANTI JOIN products AS p ON o.product = p.product;  -- left rows without a match
```

ASOF JOIN (time-series):

```sql
SELECT o.order_time, o.product, ph.price
FROM don_hang AS o
ASOF JOIN price_history AS ph
    ON o.product = ph.product AND o.order_time >= ph.valid_from;
```

Distributed / broadcast:

```sql
SELECT ... FROM dist_table AS d
GLOBAL JOIN small_dim AS s ON d.k = s.k;   -- broadcast the right side once
```

Subquery + `IN` (semi-join in disguise):

```sql
SELECT * FROM don_hang
WHERE product IN (SELECT product FROM products WHERE category = 'drink');
```

## 3. Worked Examples

### 3.1 Enrich orders with a dimension

```sql
CREATE TABLE products (product LowCardinality(String), category LowCardinality(String))
ENGINE = MergeTree ORDER BY product;
INSERT INTO products VALUES ('Banh mi','food'),('Ca phe','drink'),('Tra sua','drink');

SELECT o.city, p.category, sum(o.quantity * o.unit_price) AS revenue
FROM don_hang AS o
INNER JOIN products AS p ON o.product = p.product
GROUP BY o.city, p.category
ORDER BY revenue DESC;
```

### 3.2 ANY vs ALL

```sql
-- ALL can multiply rows when a key matches many right rows:
SELECT count() FROM don_hang o INNER JOIN products p ON o.product = p.product;

-- ANY keeps one match per left row:
SELECT count() FROM don_hang o INNER ANY JOIN products p ON o.product = p.product;
```

### 3.3 ASOF JOIN for prices valid over time

```sql
SELECT o.order_time, o.product, ph.price AS price_at_order
FROM don_hang AS o
ASOF JOIN price_history AS ph
    ON o.product = ph.product AND o.order_time >= ph.valid_from;
```

### 3.4 join_use_nulls

```sql
SELECT o.city, p.category
FROM don_hang o LEFT JOIN products p ON o.product = p.product
SETTINGS join_use_nulls = 1;    -- unmatched category -> NULL instead of ''
```

## 4. Tips & Tricks

- Put the **smaller** table on the right; it becomes the in-memory hash table.
- Prefer `ANY` when you only need the existence/first match — avoids accidental row explosion.
- Prefer `WHERE col IN (subquery)` for pure existence checks (semi-join).
- Set `join_algorithm = 'grace_hash'` or `'partial_merge'` when joins spill memory.
- Use `GLOBAL JOIN` with `Distributed` tables to broadcast the right side once.
- `USING (col)` gives a single merged key column; `ON` keeps both.
- `ASOF` requires the tables sorted by the inequality key in the `ORDER BY` to be efficient.

## 5. Common Pitfalls (Exam Traps)

- **Trap:** expecting `NULL` for unmatched rows. By default `join_use_nulls = 0` → **default values** (`''`, `0`).
- **Trap:** **`NULL` join keys never match** (`NULL = NULL` is not true). Clean keys before joining.
- **Trap:** `INNER JOIN` + `ALL` silently **multiplies rows** on duplicate keys → wrong aggregates.
- **Trap:** big table on the right → out-of-memory hash join. Reorder or use `grace_hash`.
- **Trap:** confusing `SEMI` (keep matches, no right cols) with `INNER` (adds right cols, multiplies on `ALL`).
- **Trap:** using `GLOBAL JOIN` unnecessarily on single-node tables (extra network cost).
- **Trap:** `ASOF JOIN` on unsorted data — needs the inequality column ordered for good performance.
- **Trap:** joining on a `Float` key — precision makes matches unreliable.

## 6. Hands-on Lab

```sql
-- 1. Orders + dimension
CREATE TABLE don_hang
(
    order_id UInt32, order_time DateTime, city LowCardinality(String),
    product LowCardinality(String), quantity UInt8, unit_price UInt32
) ENGINE = MergeTree ORDER BY (city, product, order_time);

INSERT INTO don_hang
SELECT order_id, order_time, city, product, quantity, unit_price
FROM file('don_hang.csv', 'CSVWithNames',
          'order_id UInt32, order_time DateTime, city String, product String, quantity UInt8, unit_price UInt32');

CREATE TABLE products (product LowCardinality(String), category LowCardinality(String))
ENGINE = MergeTree ORDER BY product;
INSERT INTO products VALUES ('Banh mi','food'),('Ca phe','drink'),('Tra sua','drink');

-- 2. Inner join + aggregate
SELECT p.category, sum(o.quantity * o.unit_price) AS revenue
FROM don_hang o INNER JOIN products p ON o.product = p.product
GROUP BY p.category ORDER BY revenue DESC;

-- 3. Existence check (semi-join via IN)
SELECT count() FROM don_hang WHERE product IN (SELECT product FROM products WHERE category = 'drink');

-- 4. Left join with NULL handling
SELECT o.city, p.category
FROM don_hang o LEFT JOIN products p ON o.product = p.product
SETTINGS join_use_nulls = 1
LIMIT 5;
```

## 7. Practice Exam Questions (with answers)

> Exam-style questions written for study — not leaked or official exam content.

**Q1. What is the default join type and strictness?**
A. `LEFT ANY`.  B. **`INNER` with `ALL`.**  C. `CROSS`.  D. `FULL SEMI`.
**Answer: B.**

**Q2. By default, unmatched columns in a `LEFT JOIN` are filled with …**
A. `NULL`.  B. **the column's default value (`''`, `0`).**  C. the previous row.  D. an error.
**Answer: B.** Unless `join_use_nulls = 1`.

**Q3. Which strictness keeps only the first match per key?**
A. `ALL`.  B. **`ANY`.**  C. `SEMI`.  D. `ANTI`.
**Answer: B.**

**Q4. Which join finds the nearest earlier row by time?**
A. `CROSS`.  B. `SEMI`.  C. **`ASOF`.**  D. `FULL`.
**Answer: C.**

**Q5. When should you use `GLOBAL JOIN`?**
A. Always.  B. **With `Distributed` tables, to broadcast the right side once.**  C. For `CROSS` joins.
D. Never.
**Answer: B.**

**Q6. Which join algorithm spills to disk under bounded memory?**
A. `hash`.  B. `direct`.  C. **`grace_hash`.**  D. `auto`.
**Answer: C.**

**Q7. A `LEFT SEMI JOIN` returns …**
A. right rows without a match.  B. **left rows that have a match, with no right columns.**  C. all rows.
D. the first match only.
**Answer: B.**

**Q8. Which is a performance pitfall?**
A. Small table on the right.  B. Using `USING`.  C. **Big table on the right causing an OOM hash join.**
D. Using `ANY`.
**Answer: C.**

## 8. References

- [JOIN](https://clickhouse.com/docs/en/sql-reference/statements/select/join)
- [ASOF JOIN](https://clickhouse.com/docs/en/sql-reference/statements/select/join#asof-join-usage)
- See also: [CTEs & Subqueries](08-cte-and-subqueries.md) · [Query Optimization](09-query-optimization.md)
