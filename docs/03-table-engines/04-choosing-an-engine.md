# Choosing an Engine — Decision Guide

> Module: 03-table-engines | Difficulty: Intermediate | Exam weight: High

## 1. Concept

There is no "best" engine — there is the engine that matches your **workload shape**. Answer four
questions and you can pick the engine deterministically:

1. **Does the data need to survive restarts?** No → consider `Memory` / `Buffer` (only as helpers).
2. **Is it a fact/event table queried at scale?** Yes → a **MergeTree** variant.
3. **Which MergeTree semantics do you need?** dedup (Replacing), sum (Summing), arbitrary aggregates
   (Aggregating), change records (Collapsing).
4. **Is it a helper** (lookup, buffer, union, in-memory set, external source) → a special/integration
   engine **around** a MergeTree.

Rule of thumb: **almost every production table that stores rows is a MergeTree-family table.**
Everything else is infrastructure around it.

## 2. Syntax & Key APIs

The engine is the last clause of `CREATE TABLE`:

```sql
CREATE TABLE t (cols...)
ENGINE = <EngineName>[(<engine args>)]
[ORDER BY | PARTITION BY | PRIMARY KEY | SETTINGS ...];   -- MergeTree family only
```

Decision inputs to check before writing DDL:

- Expected **rows/sec** and total size.
- **Update/delete** pattern (none, upsert, CDC, corrections).
- **Read** pattern (whole table, key lookup, range scan, aggregation).
- Need for **pre-aggregation** (dashboards over huge data).
- Whether the table is a **source**, **sink**, **buffer**, or **dimension**.

## 3. Worked Examples

### 3.1 Workload → engine mapping

| Workload | Choose | Why |
| --- | --- | --- |
| Append-only event/click logs | `MergeTree` | No special semantics; best scan performance. |
| Upserts (latest row per key wins) | `ReplacingMergeTree(ver)` | De-dups by sort key at merge. |
| Running counters / daily rollups | `SummingMergeTree` | Sums measures at merge. |
| Dashboards over huge data (avg, uniq, quantiles) | `AggregatingMergeTree` + MV | Stores mergeable aggregate states. |
| CDC with insert/cancel pairs | `CollapsingMergeTree` | Row folding via `sign`. |
| CDC with out-of-order events | `VersionedCollapsingMergeTree` | Deterministic folding via `version`. |
| Tiny static lookup, read whole | `TinyLog` / `Memory` | No index needed; cheap. |
| Staging a wide CSV import | `StripeLog` / `Log` | Simple append, then `INSERT ... SELECT` out. |
| Protect a target from small inserts | `Buffer` | Batches writes in RAM. |
| Small RAM set for `IN`/join | `Set` / `Join` engine | In-memory membership. |
| Query external system | `Kafka`/`MySQL`/`PostgreSQL`/`S3`/`JDBC` | Expose external data as a table. |
| Union many sharded tables | `Merge` or `Distributed` | Virtual or cluster-wide union. |
| Global query over shards | `Distributed` | Parallel reads/writes; stores nothing. |

### 3.2 Concrete schemas

```sql
-- Event stream (append-only)
CREATE TABLE events (...)
ENGINE = MergeTree PARTITION BY toYYYYMM(ts) ORDER BY (city, ts);

-- User profile upsert
CREATE TABLE profiles (user_id UInt64, name String, ver UInt64)
ENGINE = ReplacingMergeTree(ver) ORDER BY user_id;

-- Daily revenue rollup
CREATE TABLE revenue (day Date, city LowCardinality(String), total UInt64)
ENGINE = SummingMergeTree(total) ORDER BY (day, city);

-- Hourly analytics (states)
CREATE TABLE stats (
  city LowCardinality(String), hour DateTime,
  uniq AggregateFunction(uniq, UInt64))
ENGINE = AggregatingMergeTree ORDER BY (city, hour);
```

## 4. Tips & Tricks

- **Default to `MergeTree`.** Reach for a variant only when you can name the merge behaviour you
  need.
- Prefer **`argMax` / `GROUP BY`** over `FINAL` for large tables.
- Use `AggregatingMergeTree` for anything that must combine **non-additive** metrics (uniq, avg,
  quantiles, argMax) across merges.
- Layer engines: a `Kafka` source → an MV → a `MergeTree` (or `AggregatingMergeTree`) target is the
  standard ingestion blueprint.
- Keep helper engines (`Memory`, `Buffer`, `Set`) small and treat them as **cache**, not storage.
- `Distributed` for scale-out reads/writes; `ReplicatedMergeTree` for durability.

## 5. Common Pitfalls (Exam Traps)

- **"I'll just use MergeTree everywhere."** Fine for storage, but you'll reimplement dedup/summing in
  queries instead of at merge time, costing CPU forever.
- **"ReplacingMergeTree gives me upserts without FINAL."** Only after a merge; use `FINAL`/`argMax`
  for correctness.
- **"SummingMergeTree can compute averages."** No — only sums. Use `AggregatingMergeTree`.
- **"CollapsingMergeTree handles anything,"** but reading requires `sum(x*sign)` + `HAVING sum(sign) > 0`.
- **"Distributed stores data / replicates."** Neither is true.
- **"Log engines are just small MergeTrees."** They never merge and have no index.
- **Buffer/Memory for durable state.** They are volatile.

## 6. Hands-on Lab

Build one small system that uses **four** engines together and justify each choice.

1. `orders_raw` (`MergeTree`) — append-only source of `don_hang.csv` rows.
2. `orders_replacing` (`ReplacingMergeTree(ver)`) — deduplicated latest state per `order_id`.
3. `revenue_daily` (`SummingMergeTree((qty, revenue))`) — city/product rollup.
4. `stats_hourly` (`AggregatingMergeTree`) fed by an MV — hourly `uniq(buyers)` and `sum(revenue)`.
5. Query all four and explain, in one sentence each, **why that engine** was chosen.

```python
import clickhouse_connect, os
from dotenv import load_dotenv
load_dotenv()
c = clickhouse_connect.get_client(host=os.getenv("HOST"),
    user=os.getenv("USER_NAME"), password=os.getenv("PASSWORD"), secure=True)

# 1) append-only source
c.command("""CREATE TABLE IF NOT EXISTS orders_raw
(order_id UInt32, order_time DateTime, city LowCardinality(String),
 product LowCardinality(String), quantity UInt8, unit_price UInt32)
ENGINE = MergeTree PARTITION BY toYYYYMM(order_time) ORDER BY (city, order_time)""")
c.command("""INSERT INTO orders_raw
SELECT * FROM file('don_hang.csv','CSVWithNames',
 'order_id UInt32, order_time DateTime, city LowCardinality(String),
  product LowCardinality(String), quantity UInt8, unit_price UInt32')""")

# 2) upsert table
c.command("""CREATE TABLE IF NOT EXISTS orders_replacing
(order_id UInt32, city LowCardinality(String), product LowCardinality(String),
 quantity UInt8, unit_price UInt32, ver DateTime)
ENGINE = ReplacingMergeTree(ver) ORDER BY order_id""")

# 3) summing rollup
c.command("""CREATE TABLE IF NOT EXISTS revenue_daily
(city LowCardinality(String), product LowCardinality(String),
 qty UInt64, revenue UInt64)
ENGINE = SummingMergeTree((qty, revenue)) ORDER BY (city, product)""")

# 4) aggregating stats + MV
c.command("""CREATE TABLE IF NOT EXISTS stats_hourly
(city LowCardinality(String), hour DateTime,
 orders AggregateFunction(count), revenue AggregateFunction(sum, UInt64),
 buyers AggregateFunction(uniq, UInt32))
ENGINE = AggregatingMergeTree ORDER BY (city, hour)""")
c.command("""CREATE MATERIALIZED VIEW IF NOT EXISTS stats_hourly_mv TO stats_hourly AS
SELECT city, toStartOfHour(order_time) hour, countState() orders,
 sumState(toUInt64(quantity)*unit_price) revenue, uniqState(order_id) buyers
FROM orders_raw GROUP BY city, hour""")

print(c.query("SELECT city, sum(countMerge(orders)) o, sumMerge(revenue) r "
              "FROM stats_hourly GROUP BY city ORDER BY r DESC").result_set)
```

## 7. Practice Exam Questions (with answers)

> **Original, exam-style questions** — not leaked or official content.

**Q1.** A dashboard needs `uniq(users)` and `avg(order_value)` over billions of events, refreshed
incrementally. Which engine?
**A.** `AggregatingMergeTree` (stores `uniqState`/`avgState`), fed by a materialized view.

**Q2.** A profile table must always return the latest row per `user_id`. Which engine, and what do
you add for correctness before merges?
**A.** `ReplacingMergeTree(ver)`; add `FINAL` or `argMax` at query time.

**Q3.** You need per-day, per-city total revenue precomputed. Which engine?
**A.** `SummingMergeTree((qty, revenue))` with `ORDER BY (day, city)`.

**Q4.** CDC events arrive out of order but must collapse deterministically. Which engine?
**A.** `VersionedCollapsingMergeTree(sign, version)`.

**Q5.** Which engine would you put **in front of** a MergeTree to absorb thousands of tiny inserts?
**A.** `Buffer`.

**Q6.** You must run one query across 12 shards and get a global aggregate. Which engine?
**A.** `Distributed` (it fans out to shards and merges results).

**Q7.** A table is 5 rows, read in full once a day. Cheapest sensible engine?
**A.** `TinyLog` (or `Memory` if volatility is acceptable).

**Q8.** Which engine exposes a Kafka topic to ClickHouse, and where does persistence come from?
**A.** The `Kafka` engine; persistence comes from the downstream MergeTree table written by a
materialized view.

## 8. References

- ClickHouse docs — Table engines overview: <https://clickhouse.com/docs/en/engines/table-engines>
- ClickHouse docs — MergeTree family: <https://clickhouse.com/docs/en/engines/table-engines/mergetree-family>
- ClickHouse docs — Choosing a table engine (guide): <https://clickhouse.com/docs/en/engines/table-engines#choosing-a-table-engine>
- Back to module index: [03-table-engines README](README.md)
