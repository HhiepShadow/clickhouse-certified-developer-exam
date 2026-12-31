# OLAP vs OLTP

> Module: 00-orientation | Difficulty: Beginner | Study priority: High

## 1. Concept

**OLTP (Online Transaction Processing)** and **OLAP (Online Analytical Processing)** describe two
fundamentally different access patterns, and the database that serves one is usually a poor fit for
the other.

| Dimension | OLTP (Postgres, MySQL, ...) | OLAP (ClickHouse, ...) |
| --- | --- | --- |
| Typical query | Point read/write of a few rows | Scan + aggregate millions/billions of rows |
| Physical layout | **Row store** — whole rows stored together | **Column store** — each column stored together |
| Workload | Many small, concurrent transactions | Few large analytical queries |
| Latency target | Milliseconds per row op | Sub-second over huge scans |
| Writes | Frequent single-row `INSERT`/`UPDATE`/`DELETE` | Bulk `INSERT`, batch oriented |
| Concurrency | High, row-locking / MVCC | High, but tuned for analytics |
| Compression | Modest | **Very high** (columnar + specialized codecs) |
| Updates | In place, transactional | **Asynchronous mutations** |
| Index | B-tree (point/range) | Sparse primary index + skip indexes |
| Transactions | Multi-statement ACID | Best-effort per insert; no cross-table ACID |

### Why column orientation wins for analytics

Imagine a 100-column `orders` table and the query
`SELECT city, sum(amount) FROM orders GROUP BY city`.

- **Row store:** to read `city` and `amount`, the engine still pages in *all 100 columns* for every
  row — a huge amount of useless I/O. This useless I/O is called **read amplification**.
- **Column store:** only the `city` and `amount` column files are read. Two columns instead of a
  hundred. Because each column holds homogeneous values, it also **compresses far better**
  (run-length, delta, dictionary, LZ4/ZSTD), so even fewer bytes move.

### When each wins

- **OLTP wins:** point lookups by key, high-frequency small updates, strict multi-row transactional
  integrity, low-latency single-record retrieval.
- **OLAP wins:** dashboards, `GROUP BY`/aggregations, time-windowed analysis, "how many/how much"
  over event data, log/observability analytics.

ClickHouse can *also* do some OLTP-ish things (fast point lookups by primary key), but its design
is optimized for OLAP. The exam often tests whether you recognize an **OLAP-shaped** requirement.

## 2. Syntax & Key APIs

OLAP-flavored operations that map directly to ClickHouse idioms:

```sql
-- Aggregation with GROUP BY (the OLAP bread and butter)
SELECT city, count() AS orders, sum(quantity * unit_price) AS revenue
FROM lab.don_hang
GROUP BY city
ORDER BY revenue DESC;

-- Time bucketing
SELECT toStartOfHour(order_time) AS hour, sum(quantity) AS units
FROM lab.don_hang
GROUP BY hour
ORDER BY hour;
```

Contrast with an OLTP-style point lookup that ClickHouse supports but is not optimized for:

```sql
SELECT * FROM lab.don_hang WHERE order_id = 42;
```

## 3. Worked Examples

**Example 1 — Revenue per city (OLAP aggregation).**

```sql
SELECT city, sum(quantity * unit_price) AS revenue
FROM lab.don_hang
GROUP BY city
ORDER BY revenue DESC;
```

**Example 2 — Column pruning in action.** The following reads only two columns even though the table
has six:

```sql
SELECT product, avg(unit_price) AS avg_price
FROM lab.don_hang
GROUP BY product;
```

**Example 3 — Compare with many small writes (anti-pattern in OLAP).** In OLTP you might insert one
row per user action; in ClickHouse you batch:

```sql
-- Preferred: batch insert of many rows per statement
INSERT INTO lab.don_hang VALUES
  (10, '2026-01-01 10:00:00', 'Ha Noi', 'Banh mi',  2, 25000),
  (11, '2026-01-01 10:05:00', 'Da Nang', 'Ca phe',   1, 35000),
  (12, '2026-01-01 10:10:00', 'TP HCM',  'Tra sua',  3, 45000);
```

**Example 4 — Use the HTTP interface for ad-hoc OLAP (Cloud HTTPS):**

```bash
curl --user 'default:<password>' \
     --data-binary 'SELECT city, count() FROM lab.don_hang GROUP BY city FORMAT CSV' \
     https://<host>:8443
```

## 4. Tips & Tricks

- **Design `ORDER BY` around your dominant analytical filters.** Column store + sort key is what
  makes OLAP fast; a random key destroys pruning.
- **Batch inserts.** Thousands of rows per `INSERT` is normal; one row per insert creates many small
  parts and stresses merges.
- **Use `Nullable` sparingly.** It adds a null-mask column and overhead; in analytics, prefer a
  sentinel value or a separate key when you can.
- **Aggregate stores (`AggregatingMergeTree`, `SummingMergeTree`) and `MATERIALIZED VIEW`s** are
  the OLAP way to pre-compute; see [Module 04](../04-schema-design/README.md).
- **`LowCardinality` + column store** is a powerful combination for `GROUP BY` on dimension columns.
- Reach for **`count()`** (no argument) rather than `count(col)` when you just need row counts; it is
  cheaper.

## 5. Common Pitfalls (Exam Traps)

- **Using ClickHouse for OLTP.** Frequent single-row `UPDATE`/`DELETE` become asynchronous
  mutations that rewrite whole parts — expensive and slow. It is not a transactional row store.
- **Assuming ACID across tables.** ClickHouse does not provide cross-table multi-statement
  transactions the way an OLTP RDBMS does.
- **Indexing like OLTP.** Adding many secondary B-tree indexes is an OLTP idea; in ClickHouse you
  rely on the sparse primary index, skip indexes, and projections instead.
- **Ignoring read amplification.** `SELECT *` on a wide column-store table still reads every column —
  select only what you need.
- **Expecting updates to be immediate.** After a mutation, the change is applied in the background;
  querying immediately may still show old data until parts are rewritten.
- **Confusing "fast" with "OLTP".** ClickHouse answers some lookups fast, but "fast" here means
  "scans a lot of data fast", not "handles a million tiny transactions".

## 6. Hands-on Lab

**Goal:** feel the OLAP/OLTP difference against the repo dataset.

**Step 1 — OLAP aggregation over `don_hang`.**

```sql
SELECT city, count() AS orders, sum(quantity) AS units
FROM don_hang
GROUP BY city
ORDER BY orders DESC;
```

**Step 2 — Column pruning.** Compare the two queries' work conceptually (only some columns read):

```sql
SELECT count() FROM don_hang;                 -- needs 0 data columns
SELECT sum(quantity * unit_price) FROM don_hang;  -- needs 3 columns (quantity, unit_price, ...)
```

**Step 3 — Time-series bucketing.**

```sql
SELECT toStartOfHour(order_time) AS hour, sum(quantity * unit_price) AS revenue
FROM don_hang
GROUP BY hour
ORDER BY hour;
```

**Step 4 — Demonstrate the mutation/update model.** Update a price and observe the async mutation:

```sql
ALTER TABLE don_hang UPDATE unit_price = unit_price + 1000
WHERE city = 'Ha Noi';

-- Watch the mutation progress (async)
SELECT command, is_done, parts_to_do
FROM system.mutations
WHERE table = 'don_hang';
```

Notice you do not get row-by-row transactional updates — this is a background part rewrite.

**Step 5 (Python)** — run an aggregation via `clickhouse_connect`:

```python
rows = client.query(
    "SELECT city, count() AS orders FROM don_hang GROUP BY city ORDER BY orders DESC"
).result_set
print(rows)
```

## 7. Practice Exam Questions (with answers)

> Original, **exam-style** questions — not official exam content.

**Q1.** Which statement best captures *why* a column store is faster for
`SELECT avg(price) FROM t` than a row store?

- A. It indexes every row
- B. It reads only the `price` column and compresses it well, avoiding read amplification
- C. It caches entire rows in memory
- D. It uses multi-statement transactions

**Answer: B.**

**Q2.** Your application needs frequent, single-row, strongly transactional `UPDATE`s with immediate
read-your-writes semantics. Is ClickHouse the right choice?

**Answer:** No. `UPDATE`/`DELETE` in ClickHouse are **asynchronous mutations** that rewrite parts;
there is no row-level transactional update model. Use an OLTP RDBMS for that workload.

**Q3.** Given a workload "aggregate 2 billion events per day into per-hour metrics for a dashboard",
classify it and name the ideal store.

**Answer:** OLAP workload; ClickHouse (column store + aggregation), ideally with pre-aggregation via
`AggregatingMergeTree` / materialized views.

**Q4.** True or False: In ClickHouse, `SELECT *` on a 200-column table reads only the columns
referenced later in the query.

**Answer: False.** `SELECT *` returns (and therefore reads) all columns. Only selecting the columns
you need avoids reading the others.

## 8. References

- [ClickHouse — what it is / OLAP](https://clickhouse.com/docs/en/intro)
- [ClickHouse data types overview](https://clickhouse.com/docs/en/sql-reference/data-types)
- [Mutations](https://clickhouse.com/docs/en/sql-reference/statements/alter/update)
- Next: [Use Cases & Limitations](04-use-cases-and-limitations.md)
