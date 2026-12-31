# Profiling and Performance

> Module: 08-internals-and-optimization | Difficulty: Advanced | Study priority: Medium

## 1. Concept

Before you optimize, you must **measure**. ClickHouse ships several profiling surfaces:

- **`EXPLAIN`** — static views of a query *before* it runs:
  - `EXPLAIN SYNTAX` — the query after parsing/rewriting (normalized form, alias resolution).
  - `EXPLAIN AST` — the abstract syntax tree.
  - `EXPLAIN PLAN` — the logical/physical plan (default `kind = PLAN`).
  - `EXPLAIN indexes = 1` — adds the index/granule selection section.
  - `EXPLAIN PIPELINE` — the runtime processor graph.
- **`system.query_log`** — one row per executed query with rows/bytes/memory/timing and `ProfileEvents` — the ground truth for what a query actually did after it ran.
- **`system.trace_log`** — per-stack-trace samples collected by the query profiler; aggregated, these become a **flamegraph**.
- **Query profiler** — samples CPU and/or wall time (`query_profiler_cpu_time_period_ns`, `query_profiler_real_time_period_ns`).
- **ClickHouse Cloud — Query Insights** — a UI over the above: slow queries, flamegraphs, and per-query statistics.

Rule of thumb: `EXPLAIN` tells you what the planner *intends*; `query_log` and `trace_log` tell you what *actually happened*.

## 2. Syntax & Key APIs

```sql
EXPLAIN SYNTAX SELECT * FROM don_hang WHERE city = 'Ha Noi';          -- normalized SQL
EXPLAIN AST    SELECT sum(quantity) FROM don_hang;                     -- parse tree
EXPLAIN PLAN   SELECT city, count() FROM don_hang GROUP BY city;       -- logical/physical plan
EXPLAIN indexes = 1 SELECT count() FROM don_hang WHERE city = 'Ha Noi';-- + granule selection
EXPLAIN PIPELINE SELECT city, count() FROM don_hang GROUP BY city;      -- processor graph
```

```sql
-- Enable the query profiler (session).
SET query_profiler_cpu_time_period_ns  = 1000000000;  -- 1s CPU sampling
SET query_profiler_real_time_period_ns = 1000000000;  -- 1s wall-clock sampling

-- Raise what lands in trace_log (0 = nothing sampled).
SELECT value FROM system.settings WHERE name LIKE 'query_profiler%';
```

```sql
-- What a query actually cost (last 5 queries).
SELECT
    event_time, query_duration_ms,
    read_rows, read_bytes, result_rows, result_bytes,
    memory_usage, ProfileEvents['SelectedMarks'] AS marks,
    query
FROM system.query_log
WHERE type = 'QueryFinish' AND query_kind = 'Select'
ORDER BY event_time DESC
LIMIT 5;
```

## 3. Worked Examples

### 3.1 EXPLAIN indexes = 1 — the pruning ratio

```sql
EXPLAIN indexes = 1
SELECT count() FROM don_hang WHERE city = 'Ha Noi' AND order_time >= '2026-01-01';
```

Look for the `Indexes:` block: it shows the chosen `PrimaryKey`/`MinMax` conditions and `Granules: selected/total`. A small numerator means good pruning; a numerator equal to the denominator means the predicate cannot skip anything.

### 3.2 Reading real cost from query_log

```sql
-- Rows / bytes read per query, with the ratio of rows kept.
SELECT
    query_duration_ms,
    read_rows,
    read_bytes,
    result_rows,
    round(result_rows / nullIf(read_rows,0), 4) AS selectivity,
    memory_usage,
    formatReadableSize(read_bytes) AS read_size
FROM system.query_log
WHERE type = 'QueryFinish' AND query_kind = 'Select'
ORDER BY read_bytes DESC
LIMIT 10;
```

A query reading millions of rows to return hundreds is a candidate for better sorting keys or skip indexes.

### 3.3 Query profiler + flamegraph

Enable sampling, run a heavy query, then aggregate `trace_log` into stacks:

```sql
SET query_profiler_real_time_period_ns = 10000000;   -- sample every 10 ms

SELECT count() FROM numbers(500_000_000) WHERE number % 7 = 0;

SELECT
    count()                                   AS samples,
    arrayStringConcat(
        arrayReverse(arrayMap(x -> demangle(addressToSymbol(x)), trace)),
        '\n')                                  AS stack
FROM system.trace_log
WHERE event_time > now() - INTERVAL 1 MINUTE
GROUP BY trace
ORDER BY samples DESC
LIMIT 10;
```

In **ClickHouse Cloud**, the same data is rendered as a **flamegraph** in Query Insights — you can see which functions dominate CPU.

### 3.4 Where the time goes

```sql
-- Top ProfileEvents for the most recent heavy query.
SELECT
    ProfileEvents['RealTimeMicroseconds']    AS real_us,
    ProfileEvents['UserTimeMicroseconds']    AS user_us,
    ProfileEvents['OSCPUWaitMicroseconds']   AS wait_us,
    ProfileEvents['SelectedMarks']           AS marks,
    ProfileEvents['SelectedParts']           AS parts
FROM system.query_log
WHERE type = 'QueryFinish'
ORDER BY event_time DESC
LIMIT 1;
```

## 4. Tips & Tricks

- **Always `EXPLAIN indexes = 1` first** for a slow filtered query — it instantly reveals whether the primary index is pruning.
- **`system.query_log` is the exam workhorse**: `read_rows`, `read_bytes`, `memory_usage`, `query_duration_ms`. Know them by name.
- **Sampling is cheap but lossy.** Short queries may have no `trace_log` rows because the period (e.g. 1 s) never elapsed; lower the ns value for short queries.
- **`ProfileEvents` is a `Map(String, UInt64)`** — filter and index into it (e.g. `ProfileEvents['ReadBufferFromFileDescriptorReadBytes']`).
- **Use server-side settings vs client-side `send_logs_level`** to get quick diagnostics without changing the schema.

## 5. Common Pitfalls (Exam Traps)

- **Confusing `EXPLAIN` variants.** `SYNTAX` shows rewritten SQL, `PLAN` shows the plan, `PIPELINE` shows processors, `indexes = 1` adds granule selection. Mixing them up is a classic trap.
- **Trusting the plan over reality.** The planner may choose an index that at runtime selects all granules; verify with `read_rows` in `query_log`.
- **Expecting `trace_log` rows without enabling the profiler.** Default periods are large (a second); no sample often means "query was too short", not "profiler broken".
- **Reading `read_bytes` as compressed size vs uncompressed.** `read_bytes` is what was read from storage; check `ProfileEvents` for uncompressed volumes.
- **Forgetting `query_log` itself has a TTL/`flush_interval_milliseconds`** — very recent queries may not be flushed yet (`SET log_queries = 1` guarantees logging, not instant visibility).

## 6. Hands-on Lab

Goal: profile one query end-to-end on `don_hang`.

```python
# lab_08_04.py — requires clickhouse_connect and .env.
import os, uuid, time, clickhouse_connect
from dotenv import load_dotenv
load_dotenv()

client = clickhouse_connect.get_client(
    host=os.getenv("HOST"), user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"), secure=True,
)

# 1. Static analysis: pruning ratio.
print("\n".join(r[0] for r in
    client.query("EXPLAIN indexes = 1 SELECT count() FROM don_hang "
                 "WHERE city = 'Ha Noi'").result_set))

# 2. Run the query with a tag so we can find it in query_log.
tag = f"lab04-{uuid.uuid4().hex[:8]}"
client.query("SELECT city, quantile(0.9)(unit_price) FROM don_hang "
             f"GROUP BY city SETTINGS log_comment = '{tag}'")

time.sleep(8)  # give query_log time to flush

# 3. Read back its real cost.
rows = client.query(
    "SELECT read_rows, read_bytes, result_rows, memory_usage, query_duration_ms "
    "FROM system.query_log WHERE log_comment = %(t)s AND type='QueryFinish' "
    "ORDER BY event_time DESC LIMIT 1",
    parameters={"t": tag}).result_set
print("query_log:", rows)
```

**Expected result:** the `EXPLAIN` shows a small granule fraction; `query_log` returns the actual rows/bytes/memory for the labelled query.

## 7. Practice Exam Questions (with answers)

> ⚠️ Original, exam-style questions — not leaked exam content.

**Q1.** Which `EXPLAIN` form reveals how many granules a predicate selects?
**Answer:** `EXPLAIN indexes = 1` (its `Indexes:` section reports selected/total granules).

**Q2.** Which `system` table gives one row per executed query with `read_rows`, `read_bytes`, and `memory_usage`?
**Answer:** `system.query_log`.

**Q3.** Fire up the query profiler and a flamegraph is built from which table?
A. `system.metrics`
B. `system.trace_log`
C. `system.events`
D. `system.parts`
**Answer: B.** `system.trace_log` holds the sampled stack traces.

**Q4.** A query ran for 5 ms but `system.trace_log` has no rows. Most likely reason?
**Answer:** The profiler sampling period (e.g. `query_profiler_cpu_time_period_ns`) was longer than the query duration, so nothing was sampled.

**Q5.** Which three `ProfileEvents` roughly separate user CPU, real time, and OS wait?
**Answer:** `UserTimeMicroseconds`, `RealTimeMicroseconds`, `OSCPUWaitMicroseconds`.

**Q6.** Difference between `EXPLAIN PLAN` and `EXPLAIN PIPELINE`?
**Answer:** `PLAN` shows the logical/physical plan (operators, order); `PIPELINE` shows the runtime processor graph with parallelism.

**Q7.** A query reports `result_rows / read_rows` ≈ 0.0001. What does that suggest?
**Answer:** Very low selectivity — it read vastly more rows than it returned; candidate for better sorting key, skip index, or projection.

## 8. References

- [ClickHouse docs — EXPLAIN](https://clickhouse.com/docs/en/sql-reference/statements/explain)
- [ClickHouse docs — system.query_log](https://clickhouse.com/docs/en/operations/system-tables/query_log)
- [ClickHouse docs — system.trace_log](https://clickhouse.com/docs/en/operations/system-tables/trace_log)
- [ClickHouse Cloud — Query Insights](https://clickhouse.com/docs/en/cloud/get-started/query-insights)
- Related: [03-query-execution-pipeline.md](03-query-execution-pipeline.md), [09/02-system-query-log.md](../09-monitoring-and-operations/02-system-query-log.md)

---

← Prev: [03 — Query Execution Pipeline](03-query-execution-pipeline.md) · [Module 08 index](README.md) · Next: [05 — Tuning Settings](05-tuning-settings.md) →
