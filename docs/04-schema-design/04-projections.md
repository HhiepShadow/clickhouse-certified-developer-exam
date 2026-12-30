# Projections

> Module: 04-schema-design | Difficulty: Advanced | Exam weight: Medium–High

## 1. Concept

A **projection** is a stored, alternative representation of a table's data, kept **inside the same table**. A
projection can be:

- An **alternate sort order** over a subset (or all) of the columns, so a query that filters/sorts differently
  can read data already ordered the way it needs.
- A **pre-aggregation**, so an aggregate query can be answered from small precomputed rows.

Projections are **maintained automatically** on every `INSERT` and during merges. Crucially, the query planner
**transparently selects** a projection when it can answer a query more cheaply — you do **not** rewrite the query
or name the projection (unlike a materialized view, which needs a target table).

Think of a projection as a hidden mini-table with its own `ORDER BY` and, optionally, a `GROUP BY` aggregation,
physically stored alongside the base data.

### Projections vs materialized views

| Aspect | Projection | Materialized view |
| --- | --- | --- |
| Storage | Inside the base table | Separate target table |
| Query use | Automatic, transparent | You must query the target table |
| Aggregation | `GROUP BY` inside projection | Any engine (`AggregatingMergeTree`, joins…) |
| Scope | Single table | Can join/transform multiple sources |
| Backfill | `MATERIALIZE PROJECTION` | Re-run `INSERT ... SELECT` |

## 2. Syntax & Key APIs

Inline reorder projection:

```sql
CREATE TABLE don_hang
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32,
    PROJECTION by_product (SELECT * ORDER BY (product, order_time))
)
ENGINE = MergeTree
ORDER BY (city, order_time);
```

Inline aggregation projection:

```sql
ALTER TABLE don_hang
ADD PROJECTION agg_by_city (
    SELECT city, sum(quantity * unit_price) AS revenue, count() AS orders
    GROUP BY city
);
```

Backfill / manage:

```sql
ALTER TABLE don_hang MATERIALIZE PROJECTION agg_by_city;   -- build for existing parts
ALTER TABLE don_hang DROP PROJECTION agg_by_city;
```

Inspect projections:

```sql
SELECT name, type FROM system.projections WHERE table = 'don_hang';
SELECT name, rows, bytes_on_disk FROM system.projection_parts
WHERE table = 'don_hang' AND active;
```

Check whether a query used a projection:

```sql
EXPLAIN
SELECT city, sum(quantity * unit_price) FROM don_hang GROUP BY city;
```

## 3. Worked Examples

### 3.1 Aggregate answered by a projection

With `agg_by_city` in place:

```sql
SELECT city, sum(quantity * unit_price) AS revenue
FROM don_hang
GROUP BY city;
```

The planner reads the much smaller projection instead of scanning and aggregating all raw rows. `EXPLAIN` shows
the chosen projection.

### 3.2 Alternate sort order

A query that sorts by `product` (not the table sort key) can read `by_product` directly:

```sql
SELECT product, order_time
FROM don_hang
ORDER BY product, order_time
LIMIT 10;
```

### 3.3 Backfilling after adding a projection

```sql
ALTER TABLE don_hang ADD PROJECTION agg_by_city (
    SELECT city, sum(quantity * unit_price) AS revenue GROUP BY city
);
ALTER TABLE don_hang MATERIALIZE PROJECTION agg_by_city;   -- required for old parts
```

## 4. Tips & Tricks

- Add a projection only when a **recurring query pattern** clearly benefits (a different sort or an aggregate).
- Aggregation projections store raw aggregate *values* (e.g. `sum(quantity * unit_price)`), which is simple and
  fast; they are not the same as `*State`/`*Merge` in materialized views.
- `EXPLAIN` (or `EXPLAIN indexes = 1`) is the fastest way to confirm a projection is used.
- Projections share the table's part lifecycle — merges keep them consistent automatically.
- Keep the number of projections small; each adds insert cost and disk usage.
- A projection can carry a **different set of columns**, so it can serve a "wide→narrow" access pattern.

## 5. Common Pitfalls (Exam Traps)

- **Trap:** treating a projection as a queryable object. You cannot `SELECT ... FROM projection`; usage is automatic.
- **Trap:** forgetting `MATERIALIZE PROJECTION` after `ADD PROJECTION` — history stays unprojected.
- **Trap:** confusing projections with materialized views. MVs write to a **separate** table and can join.
- **Trap:** assuming projections guarantee use. The planner picks them only when it is **cheaper**.
- **Trap:** assuming a projection replaces the primary key — the base table still has its own sort key.
- **Trap:** over-projecting; each projection is extra data to write and merge.

## 6. Hands-on Lab

```sql
-- 1. Create a table with an aggregation projection
CREATE TABLE don_hang_proj
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32,
    PROJECTION agg_by_city (
        SELECT city, sum(quantity * unit_price) AS revenue, count() AS orders
        GROUP BY city
    )
)
ENGINE = MergeTree
ORDER BY (order_time);

INSERT INTO don_hang_proj
SELECT order_id, order_time, city, product, quantity, unit_price
FROM file('don_hang.csv', 'CSVWithNames',
          'order_id UInt32, order_time DateTime, city String, product String, quantity UInt8, unit_price UInt32');

-- 2. Confirm the projection is used
EXPLAIN
SELECT city, sum(quantity * unit_price) FROM don_hang_proj GROUP BY city;

-- 3. Add + backfill a second projection later
ALTER TABLE don_hang_proj ADD PROJECTION agg_by_product (
    SELECT product, sum(quantity) AS units GROUP BY product
);
ALTER TABLE don_hang_proj MATERIALIZE PROJECTION agg_by_product;

-- 4. Inspect stored projections
SELECT name, rows, bytes_on_disk FROM system.projection_parts
WHERE table = 'don_hang_proj' AND active;
```

## 7. Practice Exam Questions (with answers)

> Exam-style questions written for study — not leaked or official exam content.

**Q1. Where is a projection stored?**
A. A separate table.  B. **Inside the base table.**  C. On the client.  D. In `system.metrics`.
**Answer: B.**

**Q2. How does a query use a projection?**
A. You name it in `FROM`.  B. **Automatically, if the planner finds it cheaper.**  C. Via a `JOIN`.
D. Only with `FINAL`.
**Answer: B.**

**Q3. Which statement runs after `ADD PROJECTION` to cover existing parts?**
A. `OPTIMIZE ... FINAL`  B. **`MATERIALIZE PROJECTION ...`**  C. `REFRESH`  D. `ATTACH`.
**Answer: B.**

**Q4. Which is a genuine difference from a materialized view?**
A. Projections can join tables.  B. **MVs write to a separate target table; projections are stored in-table.**
C. Projections cannot aggregate.  D. MVs are transparent to queries.
**Answer: B.**

**Q5. A projection can contain …**
A. only aggregations.  B. **a different sort order, and/or a pre-aggregation.**  C. only joins.
D. only `String` columns.
**Answer: B.**

**Q6. What happens to projections on `INSERT`?**
A. They must be refreshed manually.  B. **They are updated automatically.**  C. They are dropped.
D. They only update hourly.
**Answer: B.**

**Q7. How do you confirm a projection was used?**
A. `system.parts`.  B. **`EXPLAIN`.**  C. `system.processes`.  D. `SHOW TABLES`.
**Answer: B.**

**Q8. Why keep projections few?**
A. There is a hard limit of one.  B. **Each adds insert cost and disk usage.**  C. They break `ORDER BY`.
D. They disable the primary key.
**Answer: B.**

## 8. References

- [Projections](https://clickhouse.com/docs/en/sql-reference/statements/alter/projection)
- [ClickHouse projections overview](https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/mergetree#projections)
- See also: [Materialized Views](06-materialized-views.md) · [Primary Key & ORDER BY](01-primary-key-and-order-by.md)
