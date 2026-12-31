# Use Cases & Limitations

> Module: 00-orientation | Difficulty: Beginner | Study priority: Medium

## 1. Concept

ClickHouse is excellent at *a specific class* of problem and deliberately mediocre at others.
Knowing the boundary prevents two costly mistakes: choosing ClickHouse for an OLTP job, and
under-using it for a job it nails.

### Where ClickHouse shines (use cases)

- **Real-time analytics.** Stream events in, dashboards out, with sub-second aggregation over large
  volumes. This is ClickHouse's original purpose (web analytics).
- **Observability / logs / traces.** Store high-cardinality structured logs and answer
  "find errors matching X in the last hour" fast. ClickHouse Logs / tracing backends and
  `clickstack`-style products build on this.
- **Time-series.** Metrics and sensor data with time-ordered ingestion and windowed aggregation
  (`toStartOfInterval`, `group by time bucket`).
- **Product analytics / behavioral data.** Funnels, retention, cohorts, event streams, A/B analysis.
- **Data warehousing / BI.** A column-store mart for wide analytics tables and `GROUP BY` reports.
- **Wide aggregation & scanning.** Anywhere "scan a lot, return a summary" beats "fetch one row".

### Where ClickHouse is the wrong tool (limitations)

- **No full cross-table ACID transactions.** You do not get multi-statement, multi-table
  transactional semantics like an OLTP RDBMS.
- **`UPDATE`/`DELETE` are asynchronous mutations.** They rewrite affected parts in the background,
  are heavy, and are not meant for high-frequency single-row changes. (There is also lightweight
  `DELETE` for some cases, but it is still not row-by-row OLTP.)
- **Joins are limited compared to RDBMS.** ClickHouse supports joins, but the model favors
  denormalized star-schema-style joins; many-to-many and complex multi-join OLTP-style queries are
  not its strength. Prefer denormalization and dictionary lookups.
- **Not for OLTP point lookups at scale.** Retrieving a single row by id millions of times per second
  is not the target; a row store or key-value store fits better.
- **Small, frequent single-row writes** create many parts and stress merges.
- **Not a full RDBMS replacement.** Constraints (`FOREIGN KEY` enforcement), stored procedures,
  triggers, and strict schema-level referential integrity differ or are absent.
- **High-concurrency tiny transactions** (many clients each doing tiny work) are not the sweet spot.

## 2. Syntax & Key APIs

Representative "use case → ClickHouse idiom" mappings:

```sql
-- Observability: search recent errors (log-style table)
SELECT count(), level
FROM logs
WHERE timestamp >= now() - INTERVAL 1 HOUR AND message ILIKE '%error%'
GROUP BY level
ORDER BY count() DESC;

-- Time-series: windowed aggregation
SELECT toStartOfInterval(ts, INTERVAL 5 MINUTE) AS bucket, avg(value) AS avg_value
FROM metrics
GROUP BY bucket
ORDER BY bucket;

-- Product analytics: retention-style distinct users per day
SELECT toDate(ts) AS day, uniqExact(user_id) AS users
FROM events
GROUP BY day
ORDER BY day;

-- Data warehousing: wide aggregation with pre-computed totals
SELECT city, sum(revenue) AS revenue
FROM sales
GROUP BY city WITH TOTALS;
```

## 3. Worked Examples

**Example 1 — Real-time analytics over `don_hang` (top products).**

```sql
SELECT product,
       count()               AS orders,
       sum(quantity)         AS units,
       sum(quantity * unit_price) AS revenue
FROM lab.don_hang
GROUP BY product
ORDER BY revenue DESC
LIMIT 5;
```

**Example 2 — Observability pattern distilled to `don_hang` (orders per city per hour).**

```sql
SELECT city, toStartOfHour(order_time) AS hour, count() AS orders
FROM lab.don_hang
GROUP BY city, hour
ORDER BY hour, city;
```

**Example 3 — Why a point lookup is not the sweet spot.** This works, but emphasizes that it is not
the design center:

```sql
SELECT * FROM lab.don_hang WHERE order_id = 7;
```

**Example 4 — Approximate aggregation (a ClickHouse strength for huge data).**

```sql
-- uniq() uses HyperLogLog: fast, memory-bounded, approximately correct
SELECT uniq(city) AS approx_distinct_cities FROM lab.don_hang;
SELECT uniqExact(city) AS exact_distinct_cities FROM lab.don_hang;
```

## 4. Tips & Tricks

- **Denormalize for OLAP.** Repeat dimension columns in the fact table instead of joining at query
  time; ClickHouse compression makes the duplicate storage cheap.
- **Use dictionaries for lookups** instead of joins when mapping codes to labels — `dictGet()` is
  fast and avoids join overhead.
- **Pre-aggregate** with `AggregatingMergeTree` and materialized views for repeated dashboards.
- **Choose approximate functions when exactness is not required:** `uniq` (HLL) instead of
  `uniqExact`, `quantileTDigest` for percentiles — dramatically cheaper on massive data.
- **Ingest in batches and consider a buffer** (e.g. `Buffer` engine or client-side batching) to avoid
  tiny-part storms.
- **`WITH TOTALS`** gives you grand totals alongside grouped results — handy for BI.

## 5. Common Pitfalls (Exam Traps)

- **Pitching ClickHouse for OLTP.** The classic wrong answer. If the requirement is "many small
  transactional writes with immediate consistency", ClickHouse is wrong.
- **Assuming deletions are instant and cheap.** `ALTER TABLE ... DELETE` is an async mutation; plan
  schema/code so you rarely need it (e.g. TTL for expiry).
- **Expecting rich join performance.** ClickHouse joins are fine for star-schema-style shapes but not
  for arbitrary OLTP query graphs; avoid many-to-many joins in hot paths.
- **Skipping pre-aggregation for repetitive dashboards.** Recomputing the same heavy aggregation on
  every page load wastes resources — use materialized views.
- **Using `uniqExact` everywhere.** On huge data prefer `uniq` unless exact counts are mandatory.
- **Treating ClickHouse as "just another SQL database".** Its strengths and constraints come from its
  column-store, merge-based design; those constraints are exam-relevant.

## 6. Hands-on Lab

**Goal:** practice recognizing and implementing the core ClickHouse use-case patterns on the repo
dataset.

**Step 1 — Real-time analytics dashboard query.**

```sql
SELECT product, sum(quantity * unit_price) AS revenue
FROM don_hang
GROUP BY product
ORDER BY revenue DESC
LIMIT 5;
```

**Step 2 — Time-series bucketing.**

```sql
SELECT toStartOfHour(order_time) AS hour, sum(quantity * unit_price) AS revenue
FROM don_hang
GROUP BY hour
ORDER BY hour;
```

**Step 3 — Approximate vs exact distinct.**

```sql
SELECT uniq(city) AS approx, uniqExact(city) AS exact FROM don_hang;
```

**Step 4 — Demonstrate a limitation: mutation weight.**

```sql
ALTER TABLE don_hang DELETE WHERE city = 'Da Nang';
SELECT command, is_done FROM system.mutations WHERE table = 'don_hang';
```

Observe that the delete is asynchronous (a mutation). Discuss why this is unsuitable for OLTP-style
row deletes.

**Step 5 (Python)** — pull a dashboard row set:

```python
rows = client.query("""
    SELECT product, sum(quantity * unit_price) AS revenue
    FROM don_hang GROUP BY product ORDER BY revenue DESC LIMIT 5
""").result_set
for r in rows:
    print(r)
```

## 7. Practice Exam Questions (with answers)

> Original, **exam-style** questions — not official exam content.

**Q1.** Which of the following is a *bad* fit for ClickHouse?

- A. Storing 10 billion log lines and querying error counts per hour
- B. A product-analytics funnel over event data
- C. A banking ledger requiring strict row-level transactional `UPDATE`s with read-your-writes
- D. A BI dashboard aggregating daily sales per city

**Answer: C.** Strict row-level transactional updates are an OLTP requirement; ClickHouse uses
asynchronous mutations.

**Q2.** What is the practical consequence of ClickHouse `DELETE` being a mutation?

**Answer:** It rewrites affected parts in the background; it is not row-by-row and not immediate, so
it should be rare — prefer TTL or schema design to avoid needing frequent deletes.

**Q3.** Name two ClickHouse features that help you *avoid joins* in analytics workloads.

**Answer:** (1) Denormalization — repeat dimension columns in the fact table; (2) dictionaries with
`dictGet()` for code→label lookups.

**Q4.** When is it acceptable (and advisable) to use `uniq()` instead of `uniqExact()`?

**Answer:** When an approximate distinct count (HyperLogLog, small error margin) is acceptable and
dataset scale makes exact counting costly.

**Q5.** True or False: ClickHouse enforces `FOREIGN KEY` referential integrity like an OLTP RDBMS.

**Answer: False.** Referential integrity enforcement differs from OLTP RDBMS behavior; design for
denormalization rather than relying on FK enforcement.

## 8. References

- [ClickHouse use cases](https://clickhouse.com/docs/en/intro)
- [Dictionary functions (`dictGet`)](https://clickhouse.com/docs/en/sql-reference/functions/ext-dict-functions)
- [Aggregate functions (`uniq`, `quantile*`)](https://clickhouse.com/docs/en/sql-reference/aggregate-functions)
- [TTL](https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/mergetree#table_engine-mergetree-ttl)
- Previous: [OLAP vs OLTP](03-olap-vs-oltp.md) | Next module: [Getting Started](../01-getting-started/README.md)
