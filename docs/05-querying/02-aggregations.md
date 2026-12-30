# Aggregations

> Module: 05-querying | Difficulty: Intermediate | Exam weight: High

## 1. Concept

Aggregation collapses many rows into fewer rows using `GROUP BY` and **aggregate functions**. ClickHouse's
aggregation layer is unusually rich: approximate aggregators, combinators that decorate any aggregate, and
grouping modifiers (`ROLLUP`, `CUBE`, `TOTALS`).

Key ideas:

- **Aggregate functions** reduce a set of values to one: `count`, `sum`, `avg`, `min`, `max`, `uniq`, `quantile`,
  `groupArray`, `argMin`/`argMax`, `any`/`anyLast`, `topK`.
- **`uniq` family**: `uniq` is **approximate** (adaptive sampling, low memory) and fast; `uniqExact` is exact but
  memory-heavy; `uniqCombined` is more accurate than `uniq` at moderate memory.
- **Combinators** modify an aggregate by suffix: `-If` (add a condition), `-State`/`-Merge` (partial/merge states),
  `-OrNull`/`-OrDefault` (empty-set handling), `-Array`, `-Map`. They can be chained (`sumIfState`, `countMergeIf`).
- **Grouping modifiers**: `WITH ROLLUP`, `WITH CUBE`, `WITH TOTALS`.
- **`GROUP BY ALL`** groups by every non-aggregated expression in the `SELECT`.

## 2. Syntax & Key APIs

```sql
SELECT city,
       sum(quantity * unit_price) AS revenue,
       count()                    AS orders,
       uniq(order_id)             AS approx_orders,
       uniqExact(order_id)        AS exact_orders,
       quantile(0.95)(unit_price) AS p95_price
FROM don_hang
GROUP BY city
HAVING revenue > 1000000
ORDER BY revenue DESC;
```

Combinators:

```sql
SELECT
    sumIf(quantity, city = 'Ha Noi')           AS hn_qty,       -- -If
    countIf(unit_price > 30000)                AS pricy,        -- -If
    avgOrNull(unit_price)                      AS avg_price,    -- -OrNull (NULL if no rows)
    sumOrDefault(quantity)                     AS qty_def,      -- -OrDefault
    groupArray(product)                        AS products,
    groupUniqArray(product)                    AS uniq_products,
    argMax(product, unit_price)                AS top_by_price  -- value at max
FROM don_hang;
```

Grouping modifiers:

```sql
SELECT city, product, sum(quantity) AS qty
FROM don_hang
GROUP BY city, product WITH ROLLUP;

SELECT city, product, sum(quantity) AS qty
FROM don_hang
GROUP BY city, product WITH CUBE;

SELECT city, sum(quantity) AS qty
FROM don_hang
GROUP BY city WITH TOTALS;
```

`GROUP BY ALL` and state columns:

```sql
SELECT city, product, sum(quantity) AS qty
FROM don_hang GROUP BY ALL;                    -- groups by city, product

-- Store/merge states (used by AggregatingMergeTree + MVs)
SELECT sumState(quantity * unit_price) AS s FROM don_hang;
SELECT sumMerge(s) FROM (SELECT sumState(quantity * unit_price) AS s FROM don_hang);
```

## 3. Worked Examples

### 3.1 Revenue and unique orders per city

```sql
SELECT city,
       sum(quantity * unit_price) AS revenue,
       uniq(order_id)             AS orders
FROM don_hang
GROUP BY city
ORDER BY revenue DESC;
```

### 3.2 `countIf` / `sumIf` pivots

```sql
SELECT product,
       countIf(city = 'Ha Noi') AS from_hn,
       countIf(city = 'Da Nang') AS from_dn,
       countIf(city = 'TP HCM')  AS from_hcm
FROM don_hang
GROUP BY product;
```

### 3.3 Quantiles

```sql
SELECT city, quantile(0.5)(unit_price) AS p50, quantile(0.95)(unit_price) AS p95
FROM don_hang GROUP BY city;
```

### 3.4 groupArray + arrayJoin (top products)

```sql
SELECT city, groupArray(product) AS products FROM don_hang GROUP BY city;
```

### 3.5 ROLLUP subtotals

```sql
SELECT city, product, sum(quantity) AS qty
FROM don_hang
GROUP BY city, product WITH ROLLUP
ORDER BY city, product;
```

`ROLLUP` adds hierarchical subtotals (`city`-only rows have `product = ''`); `WITH TOTALS` adds one grand total
available via the `Totals` row of the `FORMAT` output.

## 4. Tips & Tricks

- Prefer approximate `uniq` for dashboards; use `uniqExact` only when exactness is required.
- `median(x)` is shorthand for `quantile(0.5)(x)`; use `quantiles(0.5, 0.9, 0.99)(x)` for several at once.
- `-If` combinators avoid `WHERE`-splitting when you want several filtered aggregates in one pass.
- Use `argMin`/`argMax` to fetch a companion column at the min/max (e.g. the product with the highest price).
- `HAVING` filters **after** aggregation; `WHERE`/`PREWHERE` filter **before** — push filters down.
- `-State`/`-Merge` let you store intermediate states and merge them later (the MV pattern).
- `WITH TOTALS` returns a `Totals` block in the result `FORMAT`, not a normal row.

## 5. Common Pitfalls (Exam Traps)

- **Trap:** assuming `uniq` is exact. It is **approximate**; use `uniqExact` for exact counts.
- **Trap:** using `WHERE` on an aggregate result. Aggregates must be filtered with **`HAVING`**.
- **Trap:** `-State`/`-Merge` mismatch: reading a `*State` column with `sum()` instead of `sumMerge()`.
- **Trap:** `avg`/`sum` over an empty set returns `0`/`nan`, not NULL — use `-OrNull` when you need NULL.
- **Trap:** `count(DISTINCT a, b)` semantics vs `uniq(a, b)` — understand the multi-arg form.
- **Trap:** `ROLLUP`/`CUBE` produce rows with **default values** (e.g. `''`, `0`) for the aggregated-away columns.
- **Trap:** grouping by a `Float` column — floating-point equality makes groups unstable; avoid.
- **Trap:** forgetting `GROUP BY ALL` groups by **all** non-aggregated `SELECT` expressions.

## 6. Hands-on Lab

```sql
-- 1. Load the dataset
CREATE TABLE don_hang
(
    order_id UInt32, order_time DateTime, city LowCardinality(String),
    product LowCardinality(String), quantity UInt8, unit_price UInt32
)
ENGINE = MergeTree ORDER BY (city, product, order_time);

INSERT INTO don_hang
SELECT order_id, order_time, city, product, quantity, unit_price
FROM file('don_hang.csv', 'CSVWithNames',
          'order_id UInt32, order_time DateTime, city String, product String, quantity UInt8, unit_price UInt32');

-- 2. Revenue, unique orders, quantiles per city
SELECT city,
       sum(quantity * unit_price)  AS revenue,
       uniq(order_id)              AS approx_orders,
       uniqExact(order_id)         AS exact_orders,
       quantile(0.95)(unit_price)  AS p95
FROM don_hang GROUP BY city ORDER BY revenue DESC;

-- 3. Conditional aggregates (pivot)
SELECT product,
       countIf(city = 'Ha Noi') AS hn,
       countIf(city = 'Da Nang') AS dn,
       countIf(city = 'TP HCM')  AS hcm
FROM don_hang GROUP BY product;

-- 4. Rollup subtotals
SELECT city, product, sum(quantity) AS qty
FROM don_hang GROUP BY city, product WITH ROLLUP ORDER BY city, product;
```

## 7. Practice Exam Questions (with answers)

> Exam-style questions written for study — not leaked or official exam content.

**Q1. Which function gives an **exact** distinct count?**
A. `count()`.  B. `uniq()`.  C. **`uniqExact()`.**  D. `topK()`.
**Answer: C.**

**Q2. Which combinator adds a per-aggregate condition?**
A. `-State`.  B. **`-If`.**  C. `-Merge`.  D. `-Array`.
**Answer: B.** `sumIf(x, cond)`.

**Q3. How do you filter on an aggregate?**
A. `WHERE`.  B. `PREWHERE`.  C. **`HAVING`.**  D. `LIMIT`.
**Answer: C.**

**Q4. `sumOrNull(x)` over zero rows returns …**
A. `0`.  B. **`NULL`.**  C. `nan`.  D. an error.
**Answer: B.**

**Q5. Which returns the value of `product` at the max `unit_price`?**
A. `max(product)`.  B. **`argMax(product, unit_price)`.**  C. `any(product)`.  D. `topK(product)`.
**Answer: B.**

**Q6. `GROUP BY ALL` groups by …**
A. all columns in the table.  B. **all non-aggregated SELECT expressions.**  C. nothing.  D. the primary key.
**Answer: B.**

**Q7. To store an aggregation for later merging you use which combinator?**
A. `-If`.  B. `-OrNull`.  C. **`-State`** (and read with `-Merge`).  D. `-Array`.
**Answer: C.**

**Q8. `WITH ROLLUP` produces …**
A. only the grand total.  B. **hierarchical subtotals plus the total.**  C. no change.  D. distinct rows.
**Answer: B.**

## 8. References

- [Aggregate functions](https://clickhouse.com/docs/en/sql-reference/aggregate-functions)
- [Combinators](https://clickhouse.com/docs/en/sql-reference/aggregate-functions/combinators)
- [GROUP BY modifiers](https://clickhouse.com/docs/en/sql-reference/statements/select/group-by)
- See also: [Materialized Views](../04-schema-design/06-materialized-views.md) · [Window Functions](04-window-functions.md)
