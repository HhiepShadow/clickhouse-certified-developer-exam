# Metrics and Logs

> Module: 09-monitoring-and-operations | Difficulty: Intermediate | Study priority: Medium

## 1. Concept

Beyond query history, ClickHouse emits three kinds of runtime telemetry, each with its own `system` table:

| Table | Type | Reset | Example |
| --- | --- | --- | --- |
| `system.metrics` | **Gauge** (current value) | N/A (live) | `Query`, `MemoryTracking`, `BackgroundMergesAndMutationsPoolTask` |
| `system.events` | **Cumulative counter** | On restart | `InsertedRows`, `SelectedRows`, `Query`, `FailedQuery` |
| `system.asynchronous_metrics` | **Periodic sample** | N/A | `MemoryResident`, `Uptime`, disk/CPU-related values |

These are the same numbers you scrape from the HTTP **Prometheus endpoint** at `/metrics`, exposed with the prefixes:

- `ClickHouseMetrics_<name>` (gauges)
- `ClickHouseProfileEvents_<name>` (events/counters)
- `ClickHouseAsyncMetrics_<name>` (async metrics)

**Logs** live on disk (`clickhouse-server.log`, `clickhouse-server.err.log`) and, when enabled, in the tables `system.text_log`, `system.query_log`, `system.crash_log`.

## 2. Syntax & Key APIs

```sql
-- Gauges now.
SELECT metric, value FROM system.metrics ORDER BY value DESC LIMIT 10;

-- Cumulative counters since start.
SELECT event, value FROM system.events ORDER BY value DESC LIMIT 10;

-- Periodic samples.
SELECT metric, value, description
FROM system.asynchronous_metrics ORDER BY metric LIMIT 20;
```

```sql
-- Server log rows (if <text_log> / <query_log> sinks are enabled).
SELECT event_time, level, logger_name, message
FROM system.text_log
WHERE event_time > now() - INTERVAL 5 MINUTE AND level IN ('Error','Warning')
ORDER BY event_time DESC LIMIT 50;

-- Crash traces (should normally be empty).
SELECT event_time, signal, thread_id, substring(exception, 1, 200) AS ex
FROM system.crash_log ORDER BY event_time DESC LIMIT 5;
```

```bash
# Prometheus scrape (HTTP port; use defaults 8123 or the Cloud HTTPS port 8443).
curl -s 'https://<host>:8443/metrics' --user 'default:<password>' | head -n 20
```

## 3. Worked Examples

### 3.1 The gauges you should watch

```sql
SELECT metric, value FROM system.metrics
WHERE metric IN (
    'Query',                          -- currently executing queries
    'MemoryTracking',                 -- bytes tracked server-wide
    'BackgroundMergesAndMutationsPoolTask',
    'ReplicatedChecks',
    'Merge',                          -- merges in progress
    'TCPConnection'
) ORDER BY metric;
```

### 3.2 Counter deltas (rate) instead of raw counters

```sql
-- Counters only grow; take a delta over a window to get a rate.
WITH now_vals AS (
    SELECT value AS v FROM system.events WHERE event = 'InsertedRows'
)
SELECT v AS inserted_rows_total FROM now_vals;
```

A proper rate needs two samples spaced in time (that is what Prometheus `rate()` does for you):

```bash
# Query the counter twice ~10s apart and diff (illustrative).
curl -s 'https://<host>:8443/metrics' --user 'default:<password>' \
  | grep '^ClickHouseProfileEvents_InsertedRows' | head -n 1
```

### 3.3 Error and warning signal from logs

```sql
-- Recent warnings/errors grouped by logger.
SELECT logger_name, level, count() AS n
FROM system.text_log
WHERE event_time > now() - INTERVAL 1 HOUR AND level IN ('Warning','Error')
GROUP BY logger_name, level
ORDER BY n DESC
LIMIT 20;
```

### 3.4 Uptime and version health

```sql
SELECT
    (SELECT value FROM system.asynchronous_metrics WHERE metric = 'Uptime') AS uptime_s,
    (SELECT value FROM system.metrics WHERE metric = 'MemoryTracking')      AS mem_bytes,
    version()                                                               AS version;
```

### 3.5 ClickHouse Cloud monitoring

In **ClickHouse Cloud**, the console provides dashboards for CPU, memory, disk, and query insights; Prometheus-style metrics are also available. The same underlying numbers come from `system.metrics` / `system.events` / `system.asynchronous_metrics`, so on-prem queries transfer directly.

## 4. Tips & Tricks

- **Gauges for "how much now", counters for "how many since start".** Rates require two samples.
- **`MemoryTracking` is the server-wide memory gauge** — correlate it with per-query `query_log.memory_usage`.
- **`system.asynchronous_metrics` is sampled periodically** (not instant); good for `MemoryResident`, `Uptime`, and OS-level values.
- **`/metrics` is plain text over HTTP** — easy to `curl` and grep for one metric. Prefixes (`ClickHouseMetrics_`, `ClickHouseProfileEvents_`, `ClickHouseAsyncMetrics_`) tell you which system table it came from.
- **`system.text_log` may be empty** unless the text log sink is enabled in config; the file logs always exist on disk.

## 5. Common Pitfalls (Exam Traps)

- **Treating an event counter as a rate.** `system.events.value` is cumulative; it does not decrease and resets only on restart.
- **Confusing `system.metrics` and `system.asynchronous_metrics`.** The former is live/exact; the latter is a periodic sample.
- **Expecting `system.crash_log` to be populated** — it is normally empty; rows there mean a server crash.
- **Assuming `system.text_log` exists in every deployment** — log tables depend on configuration; do not rely on them being present.
- **Reading `MemoryTracking` as a per-query value** — it is process-wide.
- **Forgetting Cloud uses HTTPS on 8443** and requires auth for `/metrics`, not the default 8123.

## 6. Hands-on Lab

Goal: build a tiny metrics snapshot + diff.

```python
# lab_09_03.py — requires clickhouse_connect and .env.
import os, time, clickhouse_connect
from dotenv import load_dotenv
load_dotenv()

client = clickhouse_connect.get_client(
    host=os.getenv("HOST"), user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"), secure=True,
)

def snapshot():
    """Return a dict of interesting gauges and counters."""
    gauges = dict(client.query(
        "SELECT metric, value FROM system.metrics "
        "WHERE metric IN ('Query','MemoryTracking','Merge','TCPConnection')").result_set)
    counters = dict(client.query(
        "SELECT event, value FROM system.events "
        "WHERE event IN ('Query','InsertedRows','SelectedRows')").result_set)
    uptime = client.query(
        "SELECT value FROM system.asynchronous_metrics WHERE metric='Uptime'").result_set[0][0]
    return gauges, counters, uptime

g1, c1, up1 = snapshot()

# Do some work to move the counters.
for i in range(5):
    client.command("INSERT INTO don_hang VALUES "
                   f"({20000+i}, '2026-03-01 08:00:00', 'Ha Noi', 'Banh mi', 1, 25000)")

time.sleep(1)
g2, c2, up2 = snapshot()

print("Gauges now:", g2)
print("Counter deltas:", {k: c2[k]-c1.get(k,0) for k in c2})
print("Uptime (s):", up2, "| version:", client.query("SELECT version()").result_set[0][0])
```

**Expected result:** gauges that reflect current load, non-zero counter deltas after the inserts, and the server uptime/version.

## 7. Practice Exam Questions (with answers)

> ⚠️ Original, exam-style questions — not leaked exam content.

**Q1.** `system.metrics` and `system.events` — which holds gauges and which holds counters?
**Answer:** `metrics` = gauges (current values); `events` = cumulative counters.

**Q2.** Which table provides periodically-sampled values like `MemoryResident` and `Uptime`?
**Answer:** `system.asynchronous_metrics`.

**Q3.** What is the Prometheus endpoint path, and what prefixes does it use?
**Answer:** `/metrics`; prefixes `ClickHouseMetrics_`, `ClickHouseProfileEvents_`, `ClickHouseAsyncMetrics_`.

**Q4.** You want "inserts per second". Why can't you read it directly from one `system.events` value?
**Answer:** `events` values are **cumulative**; you must diff two samples over time (or use Prometheus `rate()`).

**Q5.** Which table would show a server crash trace?
**Answer:** `system.crash_log`.

**Q6.** Where do runtime text logs appear as a queryable table?
**Answer:** `system.text_log` (when the text log sink is enabled).

**Q7.** Which gauge reflects the process-wide memory currently tracked?
**Answer:** `MemoryTracking` in `system.metrics`.

## 8. References

- [ClickHouse docs — system.metrics](https://clickhouse.com/docs/en/operations/system-tables/metrics)
- [ClickHouse docs — system.events](https://clickhouse.com/docs/en/operations/system-tables/events)
- [ClickHouse docs — system.asynchronous_metrics](https://clickhouse.com/docs/en/operations/system-tables/asynchronous_metrics)
- [ClickHouse docs — Monitoring / Prometheus](https://clickhouse.com/docs/en/operations/monitoring)
- Related: [01-system-tables.md](01-system-tables.md), [04-troubleshooting.md](04-troubleshooting.md)

---

← Prev: [02 — System Query Log](02-system-query-log.md) · [Module 09 index](README.md) · Next: [04 — Troubleshooting](04-troubleshooting.md) →
