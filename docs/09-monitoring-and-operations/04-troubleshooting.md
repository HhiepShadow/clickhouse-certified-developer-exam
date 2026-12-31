# Troubleshooting

> Module: 09-monitoring-and-operations | Difficulty: Advanced | Study priority: High

## 1. Concept

Operational failures in ClickHouse are rarely mysterious once you know **which table to ask**. This file is a playbook: symptom → diagnostic query → fix. The recurring failure classes are storage pressure (too many parts, slow merges), resource limits (memory), replication lag, concurrency, stuck mutations, and disk exhaustion.

The exam loves these because they combine internals (`system.parts`, merges) with operations (`system.query_log`, `system.replicas`).

## 2. Syntax & Key APIs

```sql
-- Blanket first-look commands.
SELECT * FROM system.processes ORDER BY elapsed DESC LIMIT 10;   -- what is running
SELECT name, value FROM system.errors WHERE value > 0;           -- what has failed
SELECT name, free_space, total_space FROM system.disks;          -- disk pressure
```

## 3. Worked Examples

### 3.1 TOO_MANY_PARTS / too many parts

**Symptom:** `DB::Exception: Too many parts (N). Merges are processing significantly slower than inserts.`

```sql
-- Which table/partition is exploding?
SELECT database, table, partition, count() AS parts, sum(rows) AS rows
FROM system.parts WHERE active
GROUP BY database, table, partition
ORDER BY parts DESC LIMIT 10;

-- Are merges keeping up?
SELECT database, table, round(elapsed) AS sec, progress, num_parts
FROM system.merges ORDER BY elapsed DESC LIMIT 10;
```

**Fixes:** batch inserts (fewer, larger parts); use `async_insert`; reduce partition cardinality; only as a last resort raise `parts_to_throw_insert`. Verify with the same query recurring.

### 3.2 MEMORY_LIMIT_EXCEEDED

**Symptom:** `DB::Exception: Memory limit (total) exceeded: would use X, maximum: Y.`

```sql
-- Find who is eating memory.
SELECT query_id, user, formatReadableSize(memory_usage) AS mem, elapsed,
       substring(query,1,80) AS query
FROM system.processes ORDER BY memory_usage DESC LIMIT 10;
```

**Fixes:** raise `max_memory_usage` (if headroom exists); enable external aggregation/sort (`max_bytes_before_external_group_by`, `max_bytes_before_external_sort`); reduce `max_threads`; fix the query (add a filter / better key). Cross-check `MemoryTracking` in `system.metrics`.

### 3.3 Slow merges

**Symptom:** merges take hours; `system.merges` shows large `elapsed` and low `progress`.

```sql
SELECT database, table, round(elapsed) AS sec, progress,
       formatReadableSize(total_size_bytes_compressed) AS size,
       num_parts
FROM system.merges ORDER BY elapsed DESC LIMIT 5;
```

**Causes:** disk/IO saturation (`system.disks` free space, OS `iostat`), too many concurrent merges, huge parts near `max_bytes_to_merge_at_max_space_in_pool`. **Fixes:** add capacity, tune merge pool size/threads (server config), reduce small-insert noise so merges are larger-but-fewer.

### 3.4 Replication lag (system.replicas)

```sql
SELECT database, table, is_leader, is_readonly,
       absolute_delay, queue_size, inserts_in_queue, merges_in_queue,
       last_queue_update
FROM system.replicas ORDER BY absolute_delay DESC;
```

`absolute_delay` seconds is the lag; `queue_size` a growing backlog means a replica can't keep up. **Fixes:** check replica logs (`system.text_log`), verify network/disk, ensure the queue isn't stalled (`SYSTEM RESTART REPLICA <table>` after fixing), look for `is_readonly = 1` (disk/zk issues).

### 3.5 Too many simultaneous queries

```sql
-- Count queries per user and per connection.
SELECT user, count() AS running FROM system.processes GROUP BY user ORDER BY running DESC;
```

If you hit `TOO_MANY_SIMULTANEOUS_QUERIES`, raise `max_concurrent_queries` (server-level) or throttle clients; use quotas/profiles to protect the instance.

### 3.6 Stuck mutations

```sql
SELECT database, table, mutation_id, is_done, latest_fail_reason,
       parts_to_do, create_time
FROM system.mutations WHERE NOT is_done ORDER BY create_time;
```

A recurring `latest_fail_reason` (e.g. an OOM or a full disk) blocks the mutation queue. **Fixes:** resolve the root cause (memory/disk), then `KILL MUTATION WHERE mutation_id = '...'` to abort, or let it retry. Monitor with `system.merges` (mutations appear there too).

### 3.7 Disk full

```sql
SELECT name, path, formatReadableSize(free_space) AS free,
       formatReadableSize(keep_free_space_bytes) AS reserved,
       formatReadableSize(total_space) AS total
FROM system.disks;
```

**Fixes:** free space (drop old partitions with `ALTER TABLE ... DROP PARTITION`), add disks/volumes, lower log/`query_log` TTLs, check for runaway merges or inactive parts not yet removed.

## 4. Tips & Tricks

- **Start from `system.processes` for live issues and `system.errors` for history.** Together they orient you fast.
- **`system.query_log` for the "why (past)"**: find the query that caused the memory spike or the parts burst.
- **`SYSTEM FLUSH LOGS`** before relying on `query_log`/`text_log` for a just-happened event.
- **`is_readonly` in `system.replicas`** is the fastest replication red flag.
- **Record partitions are cheap to drop** — `DROP PARTITION` is the normal "retention" lever when disk is tight.

## 5. Common Pitfalls (Exam Traps)

- **Treating symptoms instead of causes.** Raising `parts_to_throw_insert` hides `TOO_MANY_PARTS` but worsens merge load.
- **Killing a mutation before fixing the cause** — it will simply fail again when re-run.
- **Assuming all parts are active.** Inactive parts still consume disk briefly; `active` filtering matters.
- **Ignoring `absolute_delay` units** — it is **seconds**.
- **Blaming the query when the real limit is `max_memory_usage_for_user`** (a shared budget across a user's queries).
- **Forgetting `system.replicas` is empty for non-replicated tables** — "no lag" there does not mean replication is fine; it means there is none.

## 6. Hands-on Lab

Goal: reproduce and resolve a classic fault.

```python
# lab_09_04.py — requires clickhouse_connect and .env.
import os, clickhouse_connect
from dotenv import load_dotenv
load_dotenv()

client = clickhouse_connect.get_client(
    host=os.getenv("HOST"), user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"), secure=True,
)

# 1. Fault A: many tiny inserts -> many small parts.
for i in range(30):
    client.command("INSERT INTO don_hang VALUES "
                   f"({30000+i}, '2026-04-01 08:00:00', 'Ha Noi', 'Banh mi', 1, 25000)")

parts_before = client.query(
    "SELECT count() FROM system.parts "
    "WHERE active AND table='don_hang' AND partition='202604'").result_set[0][0]
print("parts before optimize:", parts_before)

# 2. Diagnose.
for r in client.query(
    "SELECT partition, count() FROM system.parts WHERE active "
    "AND table='don_hang' GROUP BY partition ORDER BY 2 DESC LIMIT 5").result_set:
    print("   partition/parts:", r)

# 3. Resolve: merge the hot partition.
client.command("OPTIMIZE TABLE don_hang PARTITION '202604' FINAL")
parts_after = client.query(
    "SELECT count() FROM system.parts "
    "WHERE active AND table='don_hang' AND partition='202604'").result_set[0][0]
print("parts after optimize:", parts_after)

# 4. Fault B: memory limit, then fix with external aggregation.
HEAVY = "SELECT count() FROM numbers(300000000) GROUP BY number % 1000"
try:
    client.query(HEAVY + " SETTINGS max_memory_usage = 1000000")
except Exception as e:
    print("MEMORY_LIMIT_EXCEEDED reproduced:", str(e)[:80])
client.query(HEAVY + " SETTINGS max_bytes_before_external_group_by = 50000000, "
                           "max_memory_usage = 2000000000")
print("Fixed with external group by.")

# 5. Errors seen so far.
for r in client.query("SELECT name, value FROM system.errors WHERE value > 0 "
                      "ORDER BY value DESC LIMIT 5").result_set:
    print("   error counter:", r)
```

**Expected result:** parts drop after `OPTIMIZE`; the memory error is reproduced then resolved; `system.errors` shows the relevant counters.

## 7. Practice Exam Questions (with answers)

> ⚠️ Original, exam-style questions — not leaked exam content.

**Q1.** A table throws "Too many parts". Which table do you query to confirm, and what is the root cause?
**Answer:** `system.parts` (filtered by `active`, grouped by `partition`). Root cause: tiny/frequent inserts (or over-partitioning) outpacing merges.

**Q2.** Which two settings let a large `GROUP BY` / `ORDER BY` spill to disk instead of OOM-ing?
**Answer:** `max_bytes_before_external_group_by` and `max_bytes_before_external_sort`.

**Q3.** Which `system.replicas` column gives replication lag in seconds?
**Answer:** `absolute_delay`.

**Q4.** A mutation never finishes. Which table reveals the failure reason?
**Answer:** `system.mutations` (`is_done = 0`, `latest_fail_reason`).

**Q5.** Disk is full. Which table shows free space per disk?
**Answer:** `system.disks` (`free_space`, `total_space`).

**Q6.** How do you list the running queries sorted by memory to find a memory hog?
**Answer:** `SELECT ... FROM system.processes ORDER BY memory_usage DESC`.

**Q7.** A replica shows `is_readonly = 1`. What does it imply?
**Answer:** The replica cannot accept writes/process its queue (often disk/ZooKeeper/network issues); it needs investigation and recovery.

**Q8.** You raised `parts_to_throw_insert` and the error stopped. Is the problem solved?
**Answer:** No — it masks the symptom; sustained small-insert pressure will damage merge performance. Fix the insert pattern.

## 8. References

- [ClickHouse docs — Troubleshooting / best practices](https://clickhouse.com/docs/en/guides/best-practices)
- [ClickHouse docs — system.replicas](https://clickhouse.com/docs/en/operations/system-tables/replicas)
- [ClickHouse docs — system.mutations](https://clickhouse.com/docs/en/operations/system-tables/mutations)
- [ClickHouse docs — system.disks](https://clickhouse.com/docs/en/operations/system-tables/disks)
- Related: [01-system-tables.md](01-system-tables.md), [02-system-query-log.md](02-system-query-log.md), [08/01-parts-and-merges.md](../08-internals-and-optimization/01-parts-and-merges.md), [08/05-tuning-settings.md](../08-internals-and-optimization/05-tuning-settings.md)

---

← Prev: [03 — Metrics and Logs](03-metrics-and-logs.md) · [Module 09 index](README.md) · [Docs index](../README.md)
