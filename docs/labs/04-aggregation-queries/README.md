# Lab 04 — Aggregation Queries

> Exam domains: Querying & functions | Difficulty: Beginner | Estimated time: 30 min

## 1. Goal

Master the aggregation toolkit you need for the "Querying & functions" domain:

- revenue **by dimension** (`GROUP BY city`, `GROUP BY product`),
- **average order value** and totals,
- **`GROUP BY ALL`** and **`WITH TOTALS`**,
- **`quantiles()`** for distribution,
- **conditional aggregation** with `countIf` / `sumIf` (pivot without `PIVOT`).

All queries run against `don_hang_lab.orders`.

## 2. Prerequisites

- Lab 01 completed (`don_hang_lab` database exists).
- `don_hang.csv` at repo root.

## 3. Environment setup

Create and load `orders` if you did not already do it in Lab 02 (idempotent):

```bash
cd /Users/mtt/Documents/devops/clickhouse
export HOST=$(grep '^HOST=' .env | cut -d= -f2-)
export PASSWORD=$(grep '^PASSWORD=' .env | cut -d= -f2-)

curl --user "default:${PASSWORD}" \
     --data-binary 'CREATE TABLE IF NOT EXISTS don_hang_lab.orders (order_id UInt32, order_time DateTime, city LowCardinality(String), product LowCardinality(String), quantity UInt8, unit_price UInt32) ENGINE = MergeTree ORDER BY (city, order_time)' \
     "https://${HOST}:8443"

curl --user "default:${PASSWORD}" \
     "https://${HOST}:8443/?query=INSERT%20INTO%20don_hang_lab.orders%20FORMAT%20CSVWithNames" \
     --data-binary @don_hang.csv
```

Revenue in this dataset is always `quantity * unit_price` (VND).

## 4. Step-by-step instructions

### Step 1 — Revenue by city

```sql
SELECT
    city,
    count()                       AS orders,
    sum(quantity)                 AS units,
    sum(quantity * unit_price)    AS revenue
FROM don_hang_lab.orders
GROUP BY city
ORDER BY revenue DESC;
```

### Step 2 — Top products

Rank by units and by revenue:

```sql
SELECT
    product,
    sum(quantity)                 AS units,
    sum(quantity * unit_price)    AS revenue
FROM don_hang_lab.orders
GROUP BY product
ORDER BY revenue DESC;
```

### Step 3 — Average order value

```sql
SELECT
    count()                                        AS orders,
    sum(quantity * unit_price)                     AS revenue,
    avg(quantity * unit_price)                     AS avg_order_value,
    round(sum(quantity * unit_price) / count(), 2) AS avg_order_value_manual
FROM don_hang_lab.orders;
```

### Step 4 — `GROUP BY ALL`

`GROUP BY ALL` auto-fills the grouping keys from the non-aggregated `SELECT` expressions — handy for
ad-hoc exploration.

```sql
SELECT
    city,
    product,
    sum(quantity * unit_price) AS revenue
FROM don_hang_lab.orders
GROUP BY ALL
ORDER BY city, revenue DESC;
```

### Step 5 — `WITH TOTALS`

`WITH TOTALS` appends a totals row (grouping-key columns empty) to the result.

```sql
SELECT
    city,
    sum(quantity * unit_price) AS revenue
FROM don_hang_lab.orders
GROUP BY city
WITH TOTALS
ORDER BY revenue DESC;
```

> In tabular clients the totals row appears last with `city = ''` and `revenue = 220140000`.

### Step 6 — Distribution with `quantiles()`

```sql
SELECT
    quantiles(0.5, 0.9, 0.99)(quantity * unit_price) AS order_value_quantiles
FROM don_hang_lab.orders;
```

The result is an `Array(Float64)` of the requested quantiles; index 1 = p50, 2 = p90, 3 = p99.

### Step 7 — Conditional aggregation (`countIf` / `sumIf`)

Build a pivot table with one row and one column per branch — no `JOIN`, no `PIVOT`:

```sql
SELECT
    countIf(city = 'Ha Noi')                              AS ha_noi_orders,
    countIf(city = 'Da Nang')                             AS da_nang_orders,
    countIf(city = 'TP HCM')                              AS tp_hcm_orders,
    sumIf(quantity, product = 'Ca phe')                   AS ca_phe_units,
    sumIf(quantity * unit_price, product = 'Ca phe')      AS ca_phe_revenue,
    round(100 * sumIf(quantity, city = 'Ha Noi')
                / sum(quantity), 2)                       AS ha_noi_unit_pct
FROM don_hang_lab.orders;
```

### Step 8 — Per-city top product (bonus: `argMax` / `topK`)

```sql
SELECT
    city,
    argMax(product, quantity * unit_price)     AS example_top_product,
    topK(2)(product)                           AS most_frequent_products
FROM don_hang_lab.orders
GROUP BY city
ORDER BY city;
```

## 5. Expected output

Revenue by city:

```text
TP HCM   666   74690000
Ha Noi   667   72855000
Da Nang  667   72595000
```

Top products by revenue:

```text
Tra sua   1538   69210000
Nuoc ep   1480   59200000
Ca phe    1608   56280000
Banh mi   1418   35450000
```

Average order value:

```text
orders = 2000   revenue = 220140000   avg_order_value = 110070   avg_order_value_manual = 110070
```

`WITH TOTALS` totals row:

```text
''        220140000
```

Quantiles (values depend on the distribution; illustrative):

```text
[75000, 175000, 225000]
```

## 6. Verification

```sql
-- The per-city revenues sum to the grand total
SELECT sum(revenue) AS check_total FROM (
    SELECT city, sum(quantity * unit_price) AS revenue
    FROM don_hang_lab.orders GROUP BY city
);   -- 220140000

-- countIf branches reconcile with the grouped counts
SELECT countIf(city='Ha Noi') + countIf(city='Da Nang') + countIf(city='TP HCM') AS sum_branches
FROM don_hang_lab.orders;   -- 2000
```

- `check_total` = `220140000` (matches the dataset total).
- `sum_branches` = `2000`.
- `avg_order_value = avg_order_value_manual = 110070`.

## 7. Cleanup

```sql
-- Remove the table created in setup (skip if later labs still need it)
DROP TABLE IF EXISTS don_hang_lab.orders;
```

## 8. Challenge exercises

1. Compute revenue **per month** using `toStartOfMonth(order_time)` and `GROUP BY` it.
2. Replace `GROUP BY city WITH TOTALS` with `GROUP BY city WITH ROLLUP` and explain the difference
   (hint: `totals_mode`, sub-total rows).
3. Produce a single-row-per-city pivot using `sumIf` for the four product **revenues** (columns
   `banh_mi`, `ca_phe`, `tra_sua`, `nuoc_ep`).
4. Use `quantileExact`, `quantileTDigest` and `quantilesTiming` on a duration-like column and explain
   the accuracy/performance trade-off.

## 9. Solutions

```sql
-- 1. Monthly revenue
SELECT toStartOfMonth(order_time) AS month,
       sum(quantity * unit_price) AS revenue
FROM don_hang_lab.orders
GROUP BY month
ORDER BY month;
```

```sql
-- 2. ROLLUP adds hierarchical sub-total rows; WITH TOTALS adds a single grand-total row.
SELECT city, product, sum(quantity*unit_price) AS revenue
FROM don_hang_lab.orders
GROUP BY city, product WITH ROLLUP;
```

```sql
-- 3. Product-revenue pivot per city
SELECT
    city,
    sumIf(quantity*unit_price, product='Banh mi') AS banh_mi,
    sumIf(quantity*unit_price, product='Ca phe')  AS ca_phe,
    sumIf(quantity*unit_price, product='Tra sua') AS tra_sua,
    sumIf(quantity*unit_price, product='Nuoc ep') AS nuoc_ep
FROM don_hang_lab.orders
GROUP BY city
ORDER BY city;
```

```text
4. quantileExact -> exact but memory heavy; quantileTDigest -> approximate, low memory,
   fast at scale; quantilesTiming -> time-weighted for instantaneous metrics.
```
