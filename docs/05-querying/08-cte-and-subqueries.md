# CTEs & Subqueries

> Module: 05-querying | Difficulty: Intermediate | Exam weight: Medium–High

## 1. Concept

A **CTE (common table expression)** names a sub-expression so you can reuse it within a query. ClickHouse's
`WITH` clause can define two things:

- **Named scalar expressions** — a constant or a **scalar (single-value) subquery** usable anywhere in the query.
- **Named subqueries (CTEs)** — a named derived table referenced later in `FROM`.

**Subqueries** appear in three positions:

- In `FROM` (derived tables) — `SELECT ... FROM (SELECT ...)`.
- As **scalar** values — `(SELECT max(x) FROM t)` in any expression position.
- In **`IN` / `NOT IN` / `EXISTS`** predicates.

ClickHouse supports correlated subqueries in **limited** contexts; the robust pattern is to rewrite them as a
`JOIN`, `IN` (semi-join), or `EXISTS`.

## 2. Syntax & Key APIs

`WITH` named expression and scalar subquery:

```sql
WITH 0.5 AS threshold,
     (SELECT avg(unit_price) FROM don_hang) AS avg_price
SELECT count() AS expensive_orders
FROM don_hang
WHERE unit_price > avg_price * (1 + threshold);
```

`WITH` named subquery (CTE) used in `FROM`:

```sql
WITH per_city AS (
    SELECT city, sum(quantity * unit_price) AS revenue
    FROM don_hang GROUP BY city
)
SELECT * FROM per_city WHERE revenue > 1000000 ORDER BY revenue DESC;
```

Derived table (no `WITH`):

```sql
SELECT city, revenue
FROM (SELECT city, sum(quantity * unit_price) AS revenue FROM don_hang GROUP BY city)
WHERE revenue > 1000000;
```

`IN` / `NOT IN` / `EXISTS`:

```sql
SELECT count() FROM don_hang
WHERE product IN (SELECT product FROM products WHERE category = 'drink');

SELECT count() FROM don_hang
WHERE product NOT IN (SELECT product FROM products);

SELECT count() FROM don_hang o
WHERE EXISTS (SELECT 1 FROM products p WHERE p.product = o.product);
```

Tuple `IN`:

```sql
SELECT count() FROM don_hang
WHERE (city, product) IN (SELECT 'Ha Noi', 'Banh mi');
```

## 3. Worked Examples

### 3.1 Scalar subquery as a threshold

```sql
WITH (SELECT avg(unit_price) FROM don_hang) AS avg_price
SELECT city, unit_price
FROM don_hang
WHERE unit_price > avg_price
ORDER BY unit_price DESC
LIMIT 5;
```

### 3.2 CTE feeding a filter

```sql
WITH per_city AS (
    SELECT city, sum(quantity * unit_price) AS revenue
    FROM don_hang GROUP BY city
)
SELECT * FROM per_city ORDER BY revenue DESC;
```

### 3.3 Semi-join via `IN`

```sql
SELECT DISTINCT product
FROM don_hang
WHERE product IN (SELECT product FROM products WHERE category = 'drink');
```

### 3.4 `NOT IN` for anti-join

```sql
SELECT DISTINCT d.product
FROM don_hang d
WHERE d.product NOT IN (SELECT product FROM products);
```

### 3.5 Tuple membership

```sql
-- Rows whose (city, product) pair appears in a small allow-list
SELECT count() FROM don_hang
WHERE (city, product) IN (('Ha Noi', 'Banh mi'), ('Da Nang', 'Ca phe'));
```

## 4. Tips & Tricks

- Use `WITH` to define a threshold/scalar **once** and avoid repeating a subquery.
- Prefer `IN (subquery)` for existence checks — ClickHouse optimises it as a semi-join.
- A CTE in `WITH` is a **macro**: it is substituted, not materialised (unless you also create a table/MV).
- `EXISTS` on a large right side can be slower than `IN` — benchmark.
- Rewrite correlated subqueries as `JOIN`s; correlated support is limited.
- `NOT IN` with a subquery that returns NULLs can behave surprisingly — filter NULLs out first.
- `EXPLAIN SYNTAX` shows how `WITH`/subqueries are expanded.

## 5. Common Pitfalls (Exam Traps)

- **Trap:** assuming a `WITH` CTE is **materialised once**. It is a substitution macro; heavy subqueries may be re-evaluated.
- **Trap:** `NOT IN` against a set containing `NULL` — the result excludes unexpected rows (NULL semantics).
- **Trap:** expecting full **correlated subquery** support; it is limited — use joins.
- **Trap:** confusing `WITH <expr> AS x` (scalar) with `WITH x AS (SELECT ...)` (subquery).
- **Trap:** a scalar subquery returning >1 row is an error (must return one value).
- **Trap:** forgetting a CTE must be defined **before** use in the same `WITH` list order.
- **Trap:** using `IN` on a huge list of literals instead of a table/subquery.

## 6. Hands-on Lab

```sql
-- 0. Base data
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

-- 1. Scalar threshold
WITH (SELECT avg(unit_price) FROM don_hang) AS avg_price
SELECT count() AS above_avg FROM don_hang WHERE unit_price > avg_price;

-- 2. CTE + filter
WITH per_city AS (
    SELECT city, sum(quantity * unit_price) AS revenue FROM don_hang GROUP BY city)
SELECT * FROM per_city ORDER BY revenue DESC;

-- 3. Semi-join
SELECT count() FROM don_hang
WHERE product IN (SELECT product FROM products WHERE category = 'drink');

-- 4. Inspect expansion
EXPLAIN SYNTAX
SELECT * FROM don_hang WHERE product IN (SELECT product FROM products);
```

## 7. Practice Exam Questions (with answers)

> Exam-style questions written for study — not leaked or official exam content.

**Q1. How is a `WITH` subquery (CTE) treated by ClickHouse?**
A. Materialised to a temp table.  B. **Substituted as a macro into the query.**  C. Cached forever.  D. Persisted.
**Answer: B.**

**Q2. Which operates as a semi-join?**
A. `INNER JOIN`.  B. **`WHERE x IN (SELECT ...)`.**  C. `CROSS JOIN`.  D. `FULL JOIN`.
**Answer: B.**

**Q3. A scalar subquery must return …**
A. multiple rows.  B. **exactly one value.**  C. a tuple.  D. an array.
**Answer: B.**

**Q4. Which is a pitfall of `NOT IN` with a subquery?**
A. It always errors.  B. **NULLs in the subquery change the result set.**  C. It cannot be used.  D. It is a join.
**Answer: B.**

**Q5. Which clause can name both scalar expressions and subqueries?**
A. `HAVING`.  B. **`WITH`.**  C. `LIMIT`.  D. `FORMAT`.
**Answer: B.**

**Q6. ClickHouse's support for correlated subqueries is …**
A. full.  B. **limited — prefer JOIN/IN rewrites.**  C. none at all.  D. only in `RANGE`.
**Answer: B.**

**Q7. `WHERE (a, b) IN (('x', 1), ('y', 2))` tests …**
A. two scalar `IN`s.  B. **tuple membership.**  C. a Cartesian product.  D. nothing valid.
**Answer: B.**

**Q8. Which shows how subqueries expand?**
A. `SHOW CREATE`.  B. **`EXPLAIN SYNTAX`.**  C. `system.parts`.  D. `OPTIMIZE`.
**Answer: B.**

## 8. References

- [WITH clause](https://clickhouse.com/docs/en/sql-reference/statements/select/with)
- [IN operators](https://clickhouse.com/docs/en/sql-reference/operators/in)
- [EXISTS](https://clickhouse.com/docs/en/sql-reference/operators/exists)
- See also: [Joins](03-joins.md) · [Query Optimization](09-query-optimization.md)
