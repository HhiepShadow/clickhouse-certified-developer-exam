# SELECT Fundamentals

> Module: 05-querying | Difficulty: Beginner–Intermediate | Exam weight: High

## 1. Concept

The `SELECT` statement reads from one or more tables and shapes the result. ClickHouse's dialect looks like
standard SQL but adds several extensions that the exam likes to probe:

- **Aliases are visible across clauses** — you can reference a `SELECT` alias inside `WHERE`/`GROUP BY`/`ORDER BY`.
- **`PREWHERE`** — an extra filtering stage that reads fewer columns first.
- **`FINAL`** — forces merge-on-read to collapse duplicate rows for `ReplacingMergeTree`/`SummingMergeTree`/`CollapsingMergeTree`.
- **Column transformers** — `APPLY`, `EXCEPT`, `REPLACE`, and `SELECT * EXCEPT/REPLACE`.
- **`LIMIT BY`** — per-group top-N.
- **`FORMAT`** — output serialization.

### `PREWHERE` vs `WHERE`

`PREWHERE` filters rows **before** the full column set is read: only the columns referenced by the `PREWHERE`
expression plus the selected columns are read. When the `PREWHERE` condition is on a small, highly selective
column, less data is read from disk and I/O drops. ClickHouse can also **automatically move** a `WHERE` condition
into `PREWHERE` (controlled by `optimize_move_to_prewhere`). In modern versions ClickHouse decides mostly on its
own, but knowing the mechanism matters for the exam.

### `FINAL` vs `GROUP BY`

- `FINAL` applies the table engine's merge semantics **at read time** on the raw rows (e.g. keep the latest row
  per key for `ReplacingMergeTree`). It can be expensive.
- `GROUP BY` performs aggregation. It is the correct tool when you want an aggregated result, not a
  de-duplicated raw row.

## 2. Syntax & Key APIs

```sql
SELECT [DISTINCT] expressions
FROM table
[PREWHERE cond]
[WHERE cond]
[GROUP BY ...]
[HAVING ...]
[ORDER BY ... [ASC|DESC]]
[LIMIT [n] [BY expr [,...]]]
[FORMAT format];
```

Common variants:

```sql
SELECT sum(quantity * unit_price) AS revenue, city
FROM don_hang
PREWHERE city = 'Ha Noi'
WHERE quantity > 1
GROUP BY city
ORDER BY revenue DESC
LIMIT 10
FORMAT Pretty;
```

Column transformers:

```sql
SELECT * EXCEPT (order_id) FROM don_hang;
SELECT * REPLACE (quantity * unit_price AS line_total) FROM don_hang;
SELECT COLUMNS('.*_price') FROM don_hang;         -- regex column selector
SELECT sum(COLUMNS('quantity')) FROM don_hang;    -- aggregate over matching columns
```

`LIMIT ... BY` (top-N per group) and `DISTINCT ON`:

```sql
SELECT * FROM don_hang ORDER BY city, unit_price DESC LIMIT 2 BY city;
SELECT DISTINCT city FROM don_hang;
SELECT DISTINCT ON (city) city, product FROM don_hang ORDER BY city, unit_price DESC;
```

## 3. Worked Examples

### 3.1 Alias reuse in WHERE

```sql
SELECT quantity * unit_price AS line_total
FROM don_hang
WHERE line_total > 100000;      -- alias usable in WHERE (ClickHouse extension)
```

### 3.2 PREWHERE for I/O reduction

```sql
SELECT city, order_time
FROM don_hang
PREWHERE quantity >= 3
WHERE unit_price > 30000;
```

Only `quantity`, `city`, `order_time` and the filter columns are read first, pruning rows early.

### 3.3 DISTINCT

```sql
SELECT DISTINCT city FROM don_hang ORDER BY city;
SELECT DISTINCT ON (city) city, product
FROM don_hang ORDER BY city, unit_price DESC;
```

### 3.4 LIMIT BY

```sql
-- The 2 most expensive orders in each city
SELECT city, order_id, unit_price
FROM don_hang
ORDER BY city, unit_price DESC
LIMIT 2 BY city;
```

### 3.5 FORMAT

```sql
SELECT city, count() FROM don_hang GROUP BY city ORDER BY city FORMAT JSONCompact;
```

## 4. Tips & Tricks

- Put the most selective, small-column conditions in `PREWHERE` when the optimizer does not choose for you.
- Use `LIMIT BY` for per-group top-N instead of window functions when you only need the rows.
- `SELECT DISTINCT` ≈ `GROUP BY`; `count(DISTINCT x)` is shorthand for `uniq(x)`.
- Use `COLUMNS('regex')` and transformers to avoid listing many similarly named columns.
- `FINAL` is a read-time cost — prefer designing with `ReplacingMergeTree` merges and only use `FINAL` when needed.
- `ORDER BY ... NULLS FIRST/LAST` controls `Nullable` placement explicitly.

## 5. Common Pitfalls (Exam Traps)

- **Trap:** thinking `WHERE` always runs before `PREWHERE`. Order is `PREWHERE` → `WHERE` (PREWHERE is first).
- **Trap:** assuming `FINAL` is cheap. It forces extra merge work at read time.
- **Trap:** confusing `FINAL` (de-duplicate raw rows) with `GROUP BY` (aggregate).
- **Trap:** `count(*)` and `count(col)` differ for `Nullable` columns (`count(col)` skips NULLs).
- **Trap:** expecting `LIMIT n BY g` to return only `n` rows total — it returns `n` rows **per group**.
- **Trap:** assuming standard SQL alias scoping — ClickHouse lets aliases flow into `WHERE`/`GROUP BY`.
- **Trap:** forgetting `SELECT` without `ORDER BY` has **no** guaranteed row order.

## 6. Hands-on Lab

```sql
-- 1. Load the dataset
CREATE TABLE don_hang
(
    order_id UInt32, order_time DateTime, city LowCardinality(String),
    product LowCardinality(String), quantity UInt8, unit_price UInt32
)
ENGINE = MergeTree ORDER BY (city, order_time);

INSERT INTO don_hang
SELECT order_id, order_time, city, product, quantity, unit_price
FROM file('don_hang.csv', 'CSVWithNames',
          'order_id UInt32, order_time DateTime, city String, product String, quantity UInt8, unit_price UInt32');

-- 2. Filtering with an alias
SELECT quantity * unit_price AS line_total, city
FROM don_hang WHERE line_total > 100000 ORDER BY line_total DESC LIMIT 5;

-- 3. PREWHERE vs WHERE (observe columns read in system.query_log)
SELECT count() FROM don_hang PREWHERE quantity >= 3 WHERE unit_price > 30000;
SELECT count() FROM don_hang WHERE quantity >= 3 AND unit_price > 30000;

-- 4. Top-2 per city and distinct
SELECT city, order_id, unit_price FROM don_hang ORDER BY city, unit_price DESC LIMIT 2 BY city;
SELECT DISTINCT city FROM don_hang;
```

## 7. Practice Exam Questions (with answers)

> Exam-style questions written for study — not leaked or official exam content.

**Q1. Which execution order is correct?**
A. `WHERE` then `PREWHERE`.  B. **`PREWHERE` then `WHERE`.**  C. They are simultaneous.  D. `HAVING` then `WHERE`.
**Answer: B.**

**Q2. What does `FINAL` do on a `ReplacingMergeTree`?**
A. Deletes rows.  B. **Applies merge semantics at read time to return de-duplicated rows.**  C. Aggregates.
D. Compresses.
**Answer: B.**

**Q3. What does `LIMIT 2 BY city` return?**
A. 2 rows total.  B. **2 rows per distinct `city`.**  C. 2 distinct cities.  D. Nothing.
**Answer: B.**

**Q4. Which is a ClickHouse extension not in standard SQL?**
A. `GROUP BY`.  B. `ORDER BY`.  C. **Aliases usable in `WHERE`.**  D. `JOIN`.
**Answer: C.**

**Q5. `count(col)` vs `count(*)` for a `Nullable` column:**
A. Identical.  B. **`count(col)` skips NULLs.**  C. `count(*)` skips NULLs.  D. Both error.
**Answer: B.**

**Q6. Which clause reduces the columns read from disk first?**
A. `HAVING`.  B. **`PREWHERE`.**  C. `LIMIT`.  D. `FORMAT`.
**Answer: B.**

**Q7. `SELECT * EXCEPT (a) FROM t` returns …**
A. only `a`.  B. **all columns except `a`.**  C. an error.  D. `a` twice.
**Answer: B.**

**Q8. A `SELECT` without `ORDER BY` guarantees row order?**
A. Yes, insertion order.  B. Yes, primary key order.  C. **No.**  D. Only for `MergeTree`.
**Answer: C.**

## 8. References

- [ClickHouse SQL reference — SELECT](https://clickhouse.com/docs/en/sql-reference/statements/select)
- [PREWHERE](https://clickhouse.com/docs/en/sql-reference/statements/select/prewhere)
- See also: [Aggregations](02-aggregations.md) · [Query Optimization](09-query-optimization.md)
