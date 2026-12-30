# SummingMergeTree — Sum Numeric Columns on Merge

> Module: 03-table-engines | Difficulty: Intermediate | Exam weight: High

## 1. Concept

`SummingMergeTree` is designed for **pre-aggregated counters**. When parts merge, rows that share
the same **`ORDER BY` (sort) key** are collapsed into one row, and every **numeric column that is
not part of the sort key is summed**.

Precise merge semantics:

- The key used for grouping is the **sort key** (`ORDER BY`), not the primary key.
- Only columns **not present in the sort key** participate:
  - **Numeric** columns → **summed**.
  - **Non-numeric** columns (String, Array, ...) → an **arbitrary** value is kept (unspecified).
- All rows from the same key in *different partitions* are **not** merged together.
- Like every MergeTree, this happens only in the **background**; before a merge you'll still see
  multiple rows. Use `SUM` + `GROUP BY` (or `FINAL`) at query time for correctness.

The optional parameter is a list of columns to sum explicitly:

```sql
ENGINE = SummingMergeTree                 -- sum all non-key numeric columns
ENGINE = SummingMergeTree((col1, col2))   -- sum only these columns
```

## 2. Syntax & Key APIs

```sql
CREATE TABLE t
( city LowCardinality(String), product LowCardinality(String),
  qty UInt64, revenue UInt64, note String )
ENGINE = SummingMergeTree((qty, revenue))
ORDER BY (city, product)            -- grouping key
[PARTITION BY ...]
```

- Put the **dimensions** (grouping columns) in `ORDER BY`; put the **measures** outside it.
- Restricting the sum list `(qty, revenue)` prevents accidental summing of columns you want kept
  as-is (e.g. an id).
- Combine with `GROUP BY` + `sum()` on read for a correct result regardless of merge state.

## 3. Worked Examples

### 3.1 Daily revenue per city/product

```sql
CREATE TABLE revenue_daily
(
    city    LowCardinality(String),
    product LowCardinality(String),
    qty     UInt64,
    revenue UInt64
)
ENGINE = SummingMergeTree((qty, revenue))
ORDER BY (city, product);

INSERT INTO revenue_daily VALUES
  ('Ha Noi','Banh mi', 4, 100000),
  ('Ha Noi','Banh mi', 3,  75000);   -- same key -> will sum on merge

-- Before merge (may show 2 rows)
SELECT * FROM revenue_daily;

-- Correct query regardless of merge state
SELECT city, product, sum(qty) AS qty, sum(revenue) AS revenue
FROM revenue_daily
GROUP BY city, product;

OPTIMIZE TABLE revenue_daily FINAL;   -- force merge
SELECT * FROM revenue_daily;          -- -> 1 row: qty=7, revenue=175000
```

### 3.2 Populating from raw orders

```sql
-- Raw MergeTree of individual orders
-- INSERT INTO revenue_daily
SELECT
    city,
    product,
    sum(quantity)                     AS qty,
    sum(toUInt64(quantity) * unit_price) AS revenue
FROM orders
GROUP BY city, product;
```

### 3.3 Non-key String columns are unspecified

```sql
CREATE TABLE demo
( city String, product String, note String, qty UInt64 )
ENGINE = SummingMergeTree
ORDER BY (city, product);

INSERT INTO demo VALUES ('Ha Noi','Banh mi','first', 1);
INSERT INTO demo VALUES ('Ha Noi','Banh mi','second',2);
OPTIMIZE TABLE demo FINAL;
-- qty = 3 (summed). `note` is 'first' OR 'second' — arbitrary, do not depend on it.
```

## 4. Tips & Tricks

- Design the table so **every column is either a dimension (in `ORDER BY`) or an additive measure**.
- Prefer an explicit sum list when the table has ids/timestamps you don't want summed.
- `sum()` + `GROUP BY` on read is always safe and often faster than `FINAL`.
- Store measures as `UInt64`/`Float64`; summing is integer-correct for `UInt*`/`Int*`.
- Pair with a materialized view to keep a live counter table (`SummingMergeTree` is a classic MV
  target).
- Remember: merging is per-partition, so partition by a coarse key and keep all rows for one
  logical key in the same partition.

## 5. Common Pitfalls (Exam Traps)

- **Only columns NOT in the sort key are summed.** A measure accidentally included in `ORDER BY`
  is treated as a dimension and **never** summed.
- **Non-numeric columns are not summed** — an arbitrary value is retained. Never store a "last
  updated" or "max" value here expecting it to be correct; use `AggregatingMergeTree` instead.
- **Results are not final before a merge.** Without `GROUP BY`/`FINAL` you can read duplicates.
- **Different partitions never merge**, so the same key across two partitions yields two rows even
  after `OPTIMIZE FINAL`.
- **`SummingMergeTree` is not a "sum anything" engine** — it sums *numeric* columns only and applies
  to *non-key* columns only.
- Don't confuse it with `AggregatingMergeTree`: Summing is limited to plain summation; Aggregating
  supports arbitrary aggregate states (max, uniq, avg, quantiles...).

## 6. Hands-on Lab

Build a city/product revenue rollup from `don_hang.csv`.

1. Create `revenue_daily` per §3.1.
2. Insert rows already grouped by `city, product` **and** insert deliberately overlapping keys.
3. Query both raw (`SELECT *`) and corrected (`GROUP BY ... sum(...)`); compare.
4. `OPTIMIZE TABLE revenue_daily FINAL`, then show the collapsed rows match the `GROUP BY` result.
5. Add a `String comment` column outside the key and demonstrate that it is *not* summed.

```python
import clickhouse_connect, os
from dotenv import load_dotenv
load_dotenv()
c = clickhouse_connect.get_client(host=os.getenv("HOST"),
    user=os.getenv("USER_NAME"), password=os.getenv("PASSWORD"), secure=True)

c.command("""CREATE TABLE IF NOT EXISTS revenue_daily
(city LowCardinality(String), product LowCardinality(String),
 qty UInt64, revenue UInt64)
ENGINE = SummingMergeTree((qty, revenue)) ORDER BY (city, product)""")

# Insert raw rows; overlapping keys will sum on merge
c.command("""INSERT INTO revenue_daily
SELECT city, product, sum(quantity),
       sum(toUInt64(quantity) * unit_price)
FROM file('don_hang.csv','CSVWithNames',
 'order_id UInt32, order_time DateTime, city LowCardinality(String),
  product LowCardinality(String), quantity UInt8, unit_price UInt32')
GROUP BY city, product""")
c.command("INSERT INTO revenue_daily VALUES ('Ha Noi','Banh mi',1,25000)")

c.command("OPTIMIZE TABLE revenue_daily FINAL")
print(c.query("SELECT * FROM revenue_daily ORDER BY city, product").result_set)
```

## 7. Practice Exam Questions (with answers)

> **Original, exam-style questions** — not leaked or official content.

**Q1.** `SummingMergeTree ORDER BY (city, product)` with columns `qty UInt64` and `note String`.
Two rows with the same `(city, product)`. After a merge, what are `qty` and `note`?
**A.** `qty` is the sum; `note` is an arbitrary one of the values (not deterministic).

**Q2.** A column is listed as a dimension in `ORDER BY`. Will `SummingMergeTree` sum it?
**A.** No — columns in the sort key are part of the grouping key and are never summed.

**Q3.** You `INSERT` the same key into two different partitions. After `OPTIMIZE FINAL`, how many
rows for that key?
**A.** Two — merges and summation never cross partition boundaries.

**Q4.** Which query returns correct totals even before any merge?
**A.** `SELECT dims, sum(measure) FROM t GROUP BY dims` (or `SELECT ... FINAL`).

**Q5.** What does `ENGINE = SummingMergeTree((qty, revenue))` change versus
`ENGINE = SummingMergeTree`?
**A.** It sums **only** `qty` and `revenue`; other non-key numeric columns are not summed.

**Q6.** You need the **maximum** `unit_price` per key preserved after merge. Is `SummingMergeTree`
appropriate?
**A.** No — it only performs summation of numeric non-key columns. Use `AggregatingMergeTree` with
`maxState`/`maxMerge`.

**Q7.** Where should the grouping/measure columns go?
**A.** Dimensions in `ORDER BY`; additive measures outside `ORDER BY`.

## 8. References

- ClickHouse docs — SummingMergeTree: <https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/summingmergetree>
- ClickHouse docs — materialized views: <https://clickhouse.com/docs/en/sql-reference/statements/create/view#materialized-view>
- Sibling: [04-aggregating-merge-tree](04-aggregating-merge-tree.md)
