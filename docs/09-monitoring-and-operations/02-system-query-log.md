# System Query Log

> Module: 09-monitoring-and-operations | Difficulty: Intermediate | Study priority: High

## 1. Concept

`system.query_log` records **one row per query event**. It is the single most useful operations table: it answers "what ran, how expensive was it, and did it fail?".

Two things to internalise:

- **`type`** distinguishes the *kind of log entry*:
  - `QueryStart` — query began (depends on `log_queries_min_type`).
  - `QueryFinish` — query finished **successfully** (has full stats).
  - `ExceptionBeforeStart` — failed before execution began.
  - `ExceptionWhileProcessing` — failed during execution.
- **`query_kind`** narrows to `Select`, `Insert`, `Create`, etc.

Key metric columns for the exam:

| Column | Meaning |
| --- | --- |
| `query_duration_ms` | Wall-clock duration |
| `read_rows`, `read_bytes` | Rows / bytes read from storage |
| `result_rows`, `result_bytes` | Rows / bytes returned |
| `memory_usage` | Peak RAM for the query |
| `ProfileEvents` | `Map(String, UInt64)` of detailed counters |
| `exception_code`, `exception` | Error number / message (on exception rows) |

Logging is controlled by `log_queries` (default `1`). Visibility is delayed by `flush_interval_milliseconds` (default `7.5s`); force with `SYSTEM FLUSH LOGS`.

## 2. Syntax & Key APIs

On Cloud, logs are replica-local. If permitted, replace `system.query_log` with `clusterAllReplicas('default', system.query_log)` to search across replicas. Filter by time and `is_initial_query = 1` for client requests.

```sql
-- Ensure logging is on (session/global).
SET log_queries = 1;

-- Minimum event type to log (e.g. skip QueryStart).
SET log_queries_min_type = 'QUERY_FINISH';

-- Flush buffered log rows to the table immediately.
SYSTEM FLUSH LOGS;

-- Inspect the schema.
DESCRIBE TABLE system.query_log;
```

```sql
-- Most recent successful queries with cost.
SELECT
    event_time,
    user,
    query_duration_ms,
    read_rows, read_bytes,
    result_rows,
    memory_usage,
    query
FROM system.query_log
WHERE type = 'QueryFinish' AND event_time > now() - INTERVAL 1 HOUR
ORDER BY event_time DESC
LIMIT 10;
```

## 3. Worked Examples

### 3.1 Top slow queries

```sql
SELECT
    query_duration_ms,
    read_rows,
    formatReadableSize(read_bytes) AS read,
    memory_usage,
    user,
    substring(query, 1, 120) AS query
FROM system.query_log
WHERE type = 'QueryFinish' AND query_kind = 'Select'
  AND event_time > now() - INTERVAL 1 DAY
ORDER BY query_duration_ms DESC
LIMIT 10;
```

### 3.2 Most expensive by bytes read (the real "cost")

```sql
SELECT
    formatReadableSize(read_bytes) AS read,
    read_rows,
    round(result_rows / nullIf(read_rows,0), 4) AS selectivity,
    substring(query, 1, 120) AS query
FROM system.query_log
WHERE type = 'QueryFinish' AND read_bytes > 0
  AND event_time > now() - INTERVAL 1 DAY
ORDER BY read_bytes DESC
LIMIT 10;
```

### 3.3 Memory hogs

```sql
SELECT
    formatReadableSize(memory_usage) AS mem,
    query_duration_ms,
    substring(query, 1, 120) AS query
FROM system.query_log
WHERE type = 'QueryFinish'
ORDER BY memory_usage DESC
LIMIT 10;
```

### 3.4 Failing queries

```sql
SELECT
    event_time, user,
    exception_code,
    substring(exception, 1, 200) AS error,
    substring(query, 1, 120) AS query
FROM system.query_log
WHERE type IN ('ExceptionBeforeStart', 'ExceptionWhileProcessing')
  AND event_time > now() - INTERVAL 1 DAY
ORDER BY event_time DESC
LIMIT 20;
```

### 3.5 Aggregate by query hash

```sql
-- Group similar queries (normalised) to find recurring heavyweights.
SELECT
    normalized_query_hash AS hash,
    count()                     AS runs,
    round(avg(query_duration_ms)) AS avg_ms,
    max(query_duration_ms)        AS max_ms,
    sum(read_rows)              AS total_rows,
    any(substring(query,1,100)) AS sample
FROM system.query_log
WHERE type = 'QueryFinish' AND event_time > now() - INTERVAL 1 DAY
GROUP BY hash
ORDER BY total_rows DESC
LIMIT 10;
```

## 4. Tips & Tricks

- **Filter `type = 'QueryFinish'`** for finished successes; use the `Exception*` types for failures. Mixing them is the classic mistake.
- **`read_bytes` beats `read_rows`** as a cost proxy (it reflects column widths actually touched).
- **`SYSTEM FLUSH LOGS`** before querying to eliminate flush latency when you need "just now" data.
- **`system.query_thread_log`** gives per-thread rows for the same queries — useful for parallelism analysis.
- **`log_comment`** lets you tag a query (`SETTINGS log_comment = '...'`) and find it later — great for correlating from app logs.
- **`query_log` has a TTL** (configurable) and can be disabled per user via `log_queries = 0`.

## 5. Common Pitfalls (Exam Traps)

- **Comparing `read_rows` across a `QueryStart` and `QueryFinish` row** — only finished rows carry complete stats; `QueryStart` (if logged) may show zeros.
- **Assuming results are instant.** There is a flush interval; recent queries may be missing until flushed.
- **Reading `memory_usage` as total.** It is the **peak** for that query, not cumulative.
- **`result_rows = 0` is not an error** — a query may legitimately return nothing.
- **Forgetting exceptions have their own `type` values** (not `type = 'QueryFinish'`).
- **Expecting `ProfileEvents` to be a fixed set of columns** — it is a `Map`; access by key.

## 6. Hands-on Lab

Goal: find the slowest and most memory-heavy queries from real activity.

```python
# lab_09_02.py — requires clickhouse_connect and .env.
import os, uuid, time, clickhouse_connect
from dotenv import load_dotenv
load_dotenv()

client = clickhouse_connect.get_client(
    host=os.getenv("HOST"), user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"), secure=True,
)

# 1. Generate a tagged, deliberately heavy query.
tag = f"lab09-{uuid.uuid4().hex[:8]}"
client.query("SELECT city, count(), sum(quantity) FROM don_hang "
             f"GROUP BY city ORDER BY 2 DESC SETTINGS log_comment = '{tag}'")

# 2. Make sure the log is flushed.
client.command("SYSTEM FLUSH LOGS")

# 3. Retrieve its stats.
row = client.query(
    "SELECT query_duration_ms, read_rows, read_bytes, memory_usage, "
    "       result_rows, ProfileEvents['SelectedMarks'] AS marks "
    "FROM system.query_log WHERE log_comment = %(t)s AND type='QueryFinish' "
    "ORDER BY event_time DESC LIMIT 1",
    parameters={"t": tag}).result_set
print("This query:", row)

# 4. Top-5 slowest over the last day.
print("Slowest:")
for r in client.query(
    "SELECT round(query_duration_ms) AS ms, substring(query,1,60) "
    "FROM system.query_log WHERE type='QueryFinish' "
    "ORDER BY query_duration_ms DESC LIMIT 5").result_set:
    print("   ", r)
```

**Expected result:** the tagged query's exact cost, plus the slowest queries on the instance.

## 7. Practice Exam Questions (with answers)

> ⚠️ Original, exam-style questions — not leaked exam content.

**Q1.** Which `system.query_log.type` value indicates a query that **finished successfully**?
**Answer:** `QueryFinish`.

**Q2.** Which value marks a query that failed **during** execution?
**Answer:** `ExceptionWhileProcessing` (`ExceptionBeforeStart` = failed before it began).

**Q3.** Write the filter that yields only successful `SELECT`s.
**Answer:** `WHERE type = 'QueryFinish' AND query_kind = 'Select'`.

**Q4.** Which column is the best proxy for a query's I/O cost?
**Answer:** `read_bytes` (bytes read from storage).

**Q5.** You ran a query 2 seconds ago and it is missing from `query_log`. What is the likely cause?
**Answer:** The log's flush interval (`flush_interval_milliseconds`, ~7.5 s) has not elapsed — run `SYSTEM FLUSH LOGS` (or wait).

**Q6.** Which setting must be `1` for queries to be logged at all?
**Answer:** `log_queries`.

**Q7.** Where do you find per-thread breakdown for a query?
**Answer:** `system.query_thread_log`.

**Q8.** `memory_usage = 0` for a `QueryFinish` row. What does it mean?
**Answer:** The query used negligible memory (or the column was not populated for that kind); it is a **peak**, not cumulative.

## 8. References

- [ClickHouse docs — system.query_log](https://clickhouse.com/docs/en/operations/system-tables/query_log)
- [ClickHouse docs — system.query_thread_log](https://clickhouse.com/docs/en/operations/system-tables/query_thread_log)
- [ClickHouse docs — log_queries setting](https://clickhouse.com/docs/en/operations/settings/settings#log_queries)
- Related: [01-system-tables.md](01-system-tables.md), [04-troubleshooting.md](04-troubleshooting.md), [08/04-profiling-and-performance.md](../08-internals-and-optimization/04-profiling-and-performance.md)

---

← Prev: [01 — System Tables](01-system-tables.md) · [Module 09 index](README.md) · Next: [03 — Metrics and Logs](03-metrics-and-logs.md) →
