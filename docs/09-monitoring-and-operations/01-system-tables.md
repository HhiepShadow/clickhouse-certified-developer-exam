# System Tables

> Module: 09-monitoring-and-operations | Difficulty: Intermediate | Study priority: High

## 1. Concept

ClickHouse exposes its internal state through **`system.*` tables** — read-only views you query with normal SQL. They are the primary operations interface: no special dashboards required. For the exam you must recognise a table by name and know the question it answers.

Grouped by purpose:

| Area | Table | Answers |
| --- | --- | --- |
| Schema | `system.tables`, `system.columns`, `system.databases` | What tables/columns/databases exist and how they are defined |
| Storage | `system.parts`, `system.parts_columns` | Parts, sizes, granules, active state |
| Work | `system.merges`, `system.mutations` | Running merges; pending/executing mutations |
| Serving | `system.processes` (`system.processlist` alias) | Queries running right now |
| History | `system.query_log`, `system.query_thread_log` | Executed queries + per-thread detail |
| Replication | `system.replicas` | Replica health, lag, queue |
| Runtime | `system.metrics`, `system.events`, `system.asynchronous_metrics` | Gauges, counters, periodic samples |
| Config | `system.settings`, `system.clusters`, `system.macros`, `system.disks` | Settings, topology, macros, disks |
| Errors | `system.errors`, `system.crash_log` | Error counters, crash traces |
| Dictionaries | `system.dictionaries` | Dictionary status/last load |

## 2. Syntax & Key APIs

```sql
-- Schema introspection.
SELECT database, name, engine, total_rows, total_bytes
FROM system.tables WHERE database = currentDatabase();

SELECT name, type, is_in_primary_key, is_in_sorting_key
FROM system.columns
WHERE database = currentDatabase() AND table = 'don_hang';

SELECT name, engine FROM system.databases;
```

```sql
-- `system.processes` == `system.processlist`: what is running now.
SELECT query_id, user, elapsed, read_rows, memory_usage, query
FROM system.processes ORDER BY elapsed DESC;
```

```sql
-- Setting/limit catalogue and topology.
SELECT name, value FROM system.settings WHERE name = 'max_threads';
SELECT cluster, shard_num, replica_num, host_name, is_local FROM system.clusters;
SELECT macro, substitution FROM system.macros;
SELECT name, path, free_space, total_space FROM system.disks;
```

## 3. Worked Examples

### 3.1 Storage & merge health

```sql
-- Parts per table/partition (spikes => insert pressure).
SELECT database, table, partition, count() AS parts, sum(rows) AS rows
FROM system.parts WHERE active
GROUP BY database, table, partition
ORDER BY parts DESC LIMIT 10;

-- Merges in progress.
SELECT database, table, elapsed, progress, num_parts, formatReadableSize(total_size_bytes_compressed) AS size
FROM system.merges ORDER BY elapsed DESC;
```

### 3.2 Mutations

```sql
-- Anything not finished.
SELECT database, table, mutation_id, command, create_time, is_done, latest_fail_reason
FROM system.mutations WHERE NOT is_done ORDER BY create_time;
```

### 3.3 Replication

```sql
-- Replica lag and queue depth (ReplicatedMergeTree only).
SELECT database, table, is_leader, is_readonly,
       absolute_delay, queue_size, inserts_in_queue, merges_in_queue
FROM system.replicas ORDER BY absolute_delay DESC;
```

### 3.4 Errors & dictionaries

```sql
-- Accumulated error counters (non-zero == something has failed).
SELECT name, value, last_error_time, last_error_message
FROM system.errors WHERE value > 0 ORDER BY value DESC LIMIT 10;

-- Dictionary load status.
SELECT database, name, status, last_successful_update_time, element_count
FROM system.dictionaries;
```

### 3.5 Runtime gauges & counters

```sql
-- Gauges (current values).
SELECT metric, value FROM system.metrics
WHERE metric IN ('Query','MemoryTracking','BackgroundMergesAndMutationsPoolTask');

-- Cumulative counters.
SELECT event, value FROM system.events
WHERE event IN ('Query','InsertQuery','SelectedRows','InsertedRows') ORDER BY event;
```

## 4. Tips & Tricks

- **Filter `system.parts` by `active`** for "current" numbers; include inactive only to debug merge history.
- **`system.processes` and `system.query_log` complement each other:** the first is *now*, the second is *history*.
- **`system.replicas` only has rows for replicated tables** — on Cloud this is common; on single-node `MergeTree` it is empty.
- **`system.clusters`, `system.macros`, `system.disks`** are configured via XML/named collections; they show you how topology is wired.
- **`system.tables.total_bytes` / `total_rows`** give quick size estimates without scanning `system.parts`.

## 5. Common Pitfalls (Exam Traps)

- **`system.metrics` vs `system.events`:** metrics are **gauges** (instant values), events are **cumulative counters**. Swapping them is the most common confusion.
- **`system.processes` vs `system.query_log`:** one is live, the other is persisted history (and has a TTL).
- **Expecting `system.replicas` on a non-replicated table** — it will be empty.
- **`system.parts.partition` is a string** (`'202601'`), not a date; comparing to a date type fails.
- **`system.dictionaries` only lists server-wide dictionary objects** (not computed per query).
- **`system.errors` counters never reset** unless the server restarts (or via the admin tool) — a non-zero value may be historical.

## 6. Hands-on Lab

Goal: a one-shot "health check" across the key system tables.

```python
# lab_09_01.py — requires clickhouse_connect and .env.
import os, clickhouse_connect
from dotenv import load_dotenv
load_dotenv()

client = clickhouse_connect.get_client(
    host=os.getenv("HOST"), user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"), secure=True,
)

CHECKS = {
    "parts per partition": """
        SELECT table, partition, count() AS parts FROM system.parts
        WHERE active AND database = currentDatabase()
        GROUP BY table, partition ORDER BY parts DESC LIMIT 5""",
    "running queries": """
        SELECT query_id, user, elapsed, memory_usage FROM system.processes
        ORDER BY elapsed DESC LIMIT 5""",
    "merges": """
        SELECT table, round(elapsed) AS sec, progress FROM system.merges
        ORDER BY elapsed DESC LIMIT 5""",
    "error counters": """
        SELECT name, value FROM system.errors WHERE value > 0
        ORDER BY value DESC LIMIT 5""",
    "disks": """
        SELECT name, formatReadableSize(free_space) AS free,
                      formatReadableSize(total_space) AS total FROM system.disks""",
}

for label, sql in CHECKS.items():
    print(f"--- {label} ---")
    for row in client.query(sql).result_set:
        print("   ", row)
```

**Expected result:** a compact snapshot of storage, activity, and health for the lab instance.

## 7. Practice Exam Questions (with answers)

> ⚠️ Original, exam-style questions — not leaked exam content.

**Q1.** Which table lists **queries currently running**?
**Answer:** `system.processes` (alias `system.processlist`).

**Q2.** Which table would you query to find the **part count per partition**?
**Answer:** `system.parts` (filtered by `active`).

**Q3.** What is the difference between `system.metrics` and `system.events`?
**Answer:** `metrics` holds instantaneous **gauge** values; `events` holds **cumulative counters** since server start.

**Q4.** A `ReplicatedMergeTree` table is falling behind. Which table and column reveal the lag?
**Answer:** `system.replicas`, column `absolute_delay` (plus `queue_size` for backlog).

**Q5.** Which table shows whether a `REPLACE`/`DELETE` mutation has finished?
**Answer:** `system.mutations` (`is_done`, `latest_fail_reason`).

**Q6.** `system.parts.partition` returns `202601`. Why does `WHERE partition = '202601'` work but comparing to a date type not?
**Answer:** `partition` is the **string** representation of the partition key expression, not a `Date`/`DateTime`.

**Q7.** Which table enumerates cluster topology (shards and replicas)?
**Answer:** `system.clusters`.

**Q8.** Where do server-wide dictionaries appear with their load status?
**Answer:** `system.dictionaries` (`status`, `last_successful_update_time`).

## 8. References

- [ClickHouse docs — System tables](https://clickhouse.com/docs/en/operations/system-tables)
- [ClickHouse docs — system.parts](https://clickhouse.com/docs/en/operations/system-tables/parts)
- [ClickHouse docs — system.replicas](https://clickhouse.com/docs/en/operations/system-tables/replicas)
- Related: [02-system-query-log.md](02-system-query-log.md), [04-troubleshooting.md](04-troubleshooting.md), [08/01-parts-and-merges.md](../08-internals-and-optimization/01-parts-and-merges.md)

---

[Module 09 index](README.md) · Next: [02 — System Query Log](02-system-query-log.md) →
