# Window Functions

> Module: 05-querying | Difficulty: Advanced | Exam weight: High

## 1. Concept

A **window function** computes a value across a set of rows **related to the current row** — a "window" — without
collapsing those rows (unlike `GROUP BY`). The window is defined by `OVER (PARTITION BY ... ORDER BY ... frame)`:

- **`PARTITION BY`** — split rows into independent groups (like `GROUP BY`, but rows are kept).
- **`ORDER BY`** — order rows within each partition.
- **Frame** — which rows relative to the current row are visible: `ROWS BETWEEN ... AND ...` (physical) or
  `RANGE BETWEEN ... AND ...` (logical). Bounds: `UNBOUNDED PRECEDING`, `n PRECEDING`, `CURRENT ROW`,
  `n FOLLOWING`, `UNBOUNDED FOLLOWING`.

When `ORDER BY` is present, the **default frame** is `RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW` — a
common source of surprises (notably for `lead`). Windows are evaluated **after** `WHERE`/`GROUP BY` and **before**
the final `ORDER BY`/`LIMIT`.

### Functions

| Category | Functions |
| --- | --- |
| Ranking | `row_number()`, `rank()`, `dense_rank()`, `percent_rank()`, `cume_dist()`, `ntile(n)` |
| Positional | `first_value`, `last_value`, `nth_value(x, n)`, `lag`, `lead` |
| Aggregates | `sum`, `avg`, `count`, `min`, `max`, ... used with `OVER` |
| Extensions | `lagInFrame`, `leadInFrame`, `nonNegativeDerivative` |

> `lag`/`lead` (standard) and `lagInFrame`/`leadInFrame` (frame-respecting ClickHouse variants) both exist in
> current ClickHouse. Because the variants read from the **frame**, an explicit frame is often needed.

## 2. Syntax & Key APIs

```sql
SELECT city, product, revenue,
       row_number() OVER (PARTITION BY city ORDER BY revenue DESC) AS rn,
       sum(revenue) OVER (PARTITION BY city ORDER BY revenue
                          ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running,
       lag(revenue, 1) OVER (PARTITION BY city ORDER BY revenue) AS prev_rev
FROM (
    SELECT city, product, sum(quantity * unit_price) AS revenue
    FROM don_hang GROUP BY city, product
);
```

Named windows:

```sql
SELECT city, order_time, unit_price,
       sum(unit_price) OVER w AS running
FROM don_hang
WINDOW w AS (PARTITION BY city ORDER BY order_time
             ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW);
```

Frame variants:

```sql
SUM(x) OVER (ORDER BY t ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)      -- 3-row moving sum
AVG(x) OVER (ORDER BY t ROWS BETWEEN 3 PRECEDING AND 3 FOLLOWING)      -- centered moving avg
MAX(x) OVER (PARTITION BY g ORDER BY t ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING)
```

## 3. Worked Examples

### 3.1 Rank products by revenue within each city

```sql
SELECT city, product, revenue,
       row_number() OVER (PARTITION BY city ORDER BY revenue DESC) AS rn,
       rank()       OVER (PARTITION BY city ORDER BY revenue DESC) AS rnk,
       dense_rank() OVER (PARTITION BY city ORDER BY revenue DESC) AS drnk
FROM (SELECT city, product, sum(quantity * unit_price) AS revenue
      FROM don_hang GROUP BY city, product)
ORDER BY city, rn;
```

### 3.2 Running total per city

```sql
SELECT city, order_time, quantity,
       sum(quantity) OVER (PARTITION BY city ORDER BY order_time
                           ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_qty
FROM don_hang
ORDER BY city, order_time;
```

### 3.3 Compare with the previous order (lag)

```sql
SELECT order_time, unit_price,
       lag(unit_price) OVER (ORDER BY order_time) AS prev_price,
       unit_price - lag(unit_price) OVER (ORDER BY order_time) AS delta
FROM don_hang
ORDER BY order_time;
```

### 3.4 Named window + percentile bucket

```sql
SELECT city, product, revenue,
       ntile(4) OVER w AS quartile
FROM (SELECT city, product, sum(quantity * unit_price) AS revenue
      FROM don_hang GROUP BY city, product)
WINDOW w AS (PARTITION BY city ORDER BY revenue DESC);
```

## 4. Tips & Tricks

- Name repeated windows with `WINDOW w AS (...)` to avoid duplication and keep plans stable.
- Always spell out an explicit frame when using `leadInFrame`/`lead`, or you may get default values.
- Use `row_number()` (not `rank`) when you need a strictly unique sequence (e.g. top-1 per group).
- `LIMIT BY` is often faster and simpler than a window for top-N-per-group.
- Aggregate windows (`sum(...) OVER`) can replace self-joins for running totals.
- Remember windows run after `GROUP BY`; you can window over aggregated columns.

## 5. Common Pitfalls (Exam Traps)

- **Trap:** the default frame ends at `CURRENT ROW`, so `lead` can "see nothing" and return a default.
- **Trap:** confusing `rank` (gaps after ties) with `dense_rank` (no gaps) and `row_number` (always unique).
- **Trap:** window functions cannot appear in `WHERE`/`HAVING` — wrap them in a subquery and filter outside.
- **Trap:** `last_value` with the default frame returns the **current** row, not the partition's last row.
- **Trap:** omitting `ORDER BY` in the window makes aggregate windows order-agnostic (whole partition).
- **Trap:** `lagInFrame`/`leadInFrame` respect the **frame**; a wrong frame silently changes results.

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

-- 1. Rank products per city by revenue
SELECT city, product, revenue,
       row_number() OVER (PARTITION BY city ORDER BY revenue DESC) AS rn
FROM (SELECT city, product, sum(quantity * unit_price) AS revenue
      FROM don_hang GROUP BY city, product)
ORDER BY city, rn;

-- 2. Running revenue per city, in time order
SELECT city, order_time, quantity * unit_price AS line_total,
       sum(quantity * unit_price) OVER (
           PARTITION BY city ORDER BY order_time
           ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_revenue
FROM don_hang ORDER BY city, order_time;

-- 3. Previous price via lag
SELECT order_time, unit_price,
       lag(unit_price) OVER (ORDER BY order_time) AS prev_price
FROM don_hang ORDER BY order_time;
```

## 7. Practice Exam Questions (with answers)

> Exam-style questions written for study — not leaked or official exam content.

**Q1. What is the default window frame when `ORDER BY` is present?**
A. Entire partition.  B. **`RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`.**  C. `CURRENT ROW` only.
D. No frame.
**Answer: B.**

**Q2. Which function always returns unique, gap-free sequence numbers?**
A. `rank()`.  B. `dense_rank()`.  C. **`row_number()`.**  D. `ntile()`.
**Answer: C.**

**Q3. Where can a window function appear?**
A. In `WHERE`.  B. In `HAVING`.  C. **In the `SELECT` list (filter outside in a subquery).**  D. In `ON`.
**Answer: C.**

**Q4. `rank()` vs `dense_rank()` on values `[10,10,8]` (desc) gives:**
A. both `1,1,2`.  B. **`rank` → `1,1,3`; `dense_rank` → `1,1,2`.**  C. `1,2,3`.  D. `3,3,1`.
**Answer: B.**

**Q5. Which computes a 3-row moving sum?**
A. `sum(x) OVER (ORDER BY t)`.  B. **`sum(x) OVER (ORDER BY t ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)`.**
C. `sum(x) OVER ()`.  D. `sum(x)`.
**Answer: B.**

**Q6. `last_value(x) OVER (PARTITION BY g ORDER BY t)` with the default frame returns …**
A. the partition's last row.  B. **the current row's value.**  C. the first row.  D. NULL.
**Answer: B.**

**Q7. Which is a ClickHouse-specific frame-respecting lag variant?**
A. `lag`.  B. **`lagInFrame`.**  C. `prev`.  D. `shift`.
**Answer: B.**

**Q8. `ntile(4)` divides the partition into …**
A. 4 rows.  B. **4 roughly equal buckets.**  C. 4 partitions.  D. 4 columns.
**Answer: B.**

## 8. References

- [Window functions](https://clickhouse.com/docs/en/sql-reference/window-functions)
- [lagInFrame](https://clickhouse.com/docs/en/sql-reference/window-functions/lagInFrame)
- See also: [SELECT Fundamentals](01-select-fundamentals.md) · [Aggregations](02-aggregations.md)
