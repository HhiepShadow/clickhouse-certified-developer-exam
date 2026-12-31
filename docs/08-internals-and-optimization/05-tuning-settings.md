# Tuning Settings

> Module: 08-internals-and-optimization | Difficulty: Intermediate | Study priority: High

## 1. Concept

ClickHouse behaviour is governed by **settings** — named, typed parameters with server-wide defaults. You can override them (from lowest to highest precedence):

1. **`users.xml` / profile defaults** (server config; e.g. the `default` profile).
2. **Session `SET`** — applies to all subsequent queries on the connection.
3. **Per-query `SETTINGS`** — in the query text, applies to that query only.
4. **`SETTINGS` profile attached to a user** (`SET profile = '...'`, or `users.xml`).

> ⚠️ Some settings are **read-only** in Cloud/managed deployments (e.g. many server-level recovery/merge settings) — you may see "cannot be changed" errors. Query- and session-level settings generally work.

Settings fall into a few families you must know for the exam: **parallelism**, **memory**, **insert**, **reading order**, **joins**, and **experimental** toggles.

## 2. Syntax & Key APIs

```sql
-- Session-scoped.
SET max_threads = 8;
SET max_memory_usage = 20000000000;          -- 20e9 bytes

-- Query-scoped (do not affect the session).
SELECT count() FROM don_hang SETTINGS max_threads = 2;

-- Switch settings profile (privilege permitting).
SET profile = 'default';
```

```sql
-- Discover settings and who changed them.
SELECT name, value, changed, readonly, type, description
FROM system.settings
WHERE name IN ('max_threads','max_memory_usage',
               'max_bytes_before_external_group_by','max_bytes_before_external_sort',
               'max_insert_threads','optimize_read_in_order',
               'use_uncompressed_cache','join_algorithm')
ORDER BY name;

-- Settings that differ from their default right now.
SELECT name, value, default, changed FROM system.settings WHERE changed;
```

## 3. Worked Examples

### 3.1 The settings that matter most

```sql
-- Parallelism / memory.
SET max_threads = 8;                              -- CPUs per query (default auto)
SET max_memory_usage = 10000000000;               -- per-query RAM budget (bytes)
SET max_memory_usage_for_user = 20000000000;      -- across a user's queries

-- Spill heavy GROUP BY / ORDER BY to disk instead of OOM-ing.
SET max_bytes_before_external_group_by = 5000000000;
SET max_bytes_before_external_sort        = 5000000000;

-- Insert parallelism (how many threads build a part in SELECT ... INSERT).
SET max_insert_threads = 4;

-- Keep the physical sort order when it already matches ORDER BY.
SET optimize_read_in_order = 1;

-- Join strategy.
SET join_algorithm = 'hash';        -- hash | partial_merge | grace_hash | direct ...

-- Legacy page cache option (largely superseded by the built-in page cache).
SET use_uncompressed_cache = 0;
```

### 3.2 Reproduce and fix MEMORY_LIMIT_EXCEEDED

```sql
-- Tiny memory budget + big aggregation -> MEMORY_LIMIT_EXCEEDED.
SET max_memory_usage = 1000000;
SELECT count() FROM numbers(200_000_000) GROUP BY number % 100;

-- Fix: allow spilling to disk so the aggregation completes.
SET max_bytes_before_external_group_by = 50000000;  -- flush partial states to disk
SET max_memory_usage = 2000000000;
SELECT count() FROM numbers(200_000_000) GROUP BY number % 100;
```

`max_bytes_before_external_group_by` (and `..._sort`) set the point at which a stage **spills** its intermediate data to disk rather than holding it all in RAM.

### 3.3 Per-query override + profiles

```sql
-- Only this query is constrained; the session default is untouched.
SELECT count() FROM don_hang SETTINGS max_threads = 1, max_execution_time = 5;

-- Inspect the active profile via system tables (users/settings profiles live in config).
SELECT value FROM system.settings WHERE name = 'max_threads';
```

### 3.4 Why `join_algorithm` matters

```sql
-- Hash join builds an in-memory table from the right side: fast, memory-hungry.
SELECT count()
FROM don_hang h
JOIN (SELECT 'Ha Noi' AS city, 1 AS flag) c USING (city)
SETTINGS join_algorithm = 'hash';

-- Grace-hash spills to disk when the build side is huge.
SELECT count()
FROM don_hang h
JOIN (SELECT city FROM don_hang GROUP BY city) c USING (city)
SETTINGS join_algorithm = 'grace_hash';
```

## 4. Tips & Tricks

- **Always prefer per-query `SETTINGS`** over global `SET` in shared environments — it is reproducible and self-documenting.
- **`max_memory_usage` is per query; `max_memory_usage_for_user` is per user.** Set both in multi-tenant setups.
- **External group by/sort trade RAM for disk I/O.** Enable only when a query genuinely exceeds RAM; they slow a query that already fits.
- **`max_insert_threads` speeds up `INSERT ... SELECT` from large sources** but does not help single-row inserts.
- **`optimize_read_in_order`** shines with `ORDER BY <sort key> LIMIT n`.
- **Check `system.settings.changed`** to see what your session has altered — a quick sanity check.
- **Experimental settings are prefixed `allow_experimental_*`** (e.g. `allow_experimental_analyzer` historically). They are opt-in and can change between versions — know they exist, use cautiously.

## 5. Common Pitfalls (Exam Traps)

- **`max_threads` ≠ magic speedup.** Oversubscription hurts; core count is the practical ceiling.
- **Confusing `max_memory_usage` (single query) with `max_memory_usage_for_user` (all queries of a user).** Both appear in exams.
- **Enabling external group by "just in case".** It reduces performance when data already fits in RAM.
- **Expecting `use_uncompressed_cache` to be a big win** — the uncompressed/page cache is largely automatic now.
- **Changing server-level settings in Cloud.** Many are read-only; expect an error, not a silent ignore.
- **Thinking `SET` inside a script persists across sessions.** Settings are connection-scoped; each new `clickhouse_connect` client starts from defaults.

## 6. Hands-on Lab

Goal: feel the effect of tuning settings.

```python
# lab_08_05.py — requires clickhouse_connect and .env.
import os, time, clickhouse_connect
from dotenv import load_dotenv
load_dotenv()

client = clickhouse_connect.get_client(
    host=os.getenv("HOST"), user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"), secure=True,
)

HEAVY = "SELECT count() FROM numbers(300000000) GROUP BY number % 1000"

# 1. Constrain memory to force the classic error.
try:
    client.query(HEAVY + " SETTINGS max_memory_usage = 1000000")
except Exception as e:
    print("Expected failure:", str(e)[:120])

# 2. Fix with external aggregation (both queries use per-query SETTINGS).
t0 = time.time()
client.query(HEAVY + " SETTINGS max_bytes_before_external_group_by = 50000000, "
                           "max_memory_usage = 2000000000")
print(f"with external group by: {time.time()-t0:.2f}s")

# 3. Compare thread counts.
for th in (1, 8):
    t0 = time.time()
    client.query(HEAVY + f" SETTINGS max_threads = {th}")
    print(f"max_threads={th}: {time.time()-t0:.2f}s")

# 4. Show which settings are non-default in this session.
print(client.query("SELECT name, value FROM system.settings WHERE changed").result_set)
```

**Expected result:** step 1 raises a memory exception; step 2 completes by spilling to disk; step 3 shows fewer seconds at more threads; step 4 lists the changed settings.

## 7. Practice Exam Questions (with answers)

> ⚠️ Original, exam-style questions — not leaked exam content.

**Q1.** Which setting limits RAM for a **single** query, and which limits it for **all** of a user's queries?
**Answer:** `max_memory_usage` (per query) and `max_memory_usage_for_user` (per user).

**Q2.** A large `GROUP BY` fails with `MEMORY_LIMIT_EXCEEDED`. Which setting lets it spill partial states to disk?
**Answer:** `max_bytes_before_external_group_by` (analogously `max_bytes_before_external_sort` for sorting).

**Q3.** How do you apply a setting to **one** query only?
A. `SET name = value` before it.
B. Append `SETTINGS name = value` to the query.
C. Edit `users.xml`.
D. `ALTER TABLE ... SETTING`.
**Answer: B.** (A is session-wide; C is a profile change; D is a table-level setting, not a query setting.)

**Q4.** Which setting controls threads used by parallel `INSERT ... SELECT`?
**Answer:** `max_insert_threads`.

**Q5.** What does `optimize_read_in_order` do?
**Answer:** It lets a query that reads in the table's physical `ORDER BY` order avoid an explicit sort (great with `LIMIT`).

**Q6.** Name a `join_algorithm` value that spills to disk for large inputs.
**Answer:** `grace_hash` (also `partial_merge` for sorted/spilling merges).

**Q7.** True/False: `SET max_threads = 4;` persists for future connections.
**Answer:** **False.** It applies to the current session/connection only.

**Q8.** Why might a setting change fail in ClickHouse Cloud?
**Answer:** Many server-level settings are **read-only** in managed deployments; only session/query-level settings can be modified.

## 8. References

- [ClickHouse docs — Settings reference](https://clickhouse.com/docs/en/operations/settings/settings)
- [ClickHouse docs — Restrictions / limits](https://clickhouse.com/docs/en/operations/settings/query-complexity)
- [ClickHouse docs — system.settings](https://clickhouse.com/docs/en/operations/system-tables/settings)
- Related: [03-query-execution-pipeline.md](03-query-execution-pipeline.md), [04-profiling-and-performance.md](04-profiling-and-performance.md), [09/04-troubleshooting.md](../09-monitoring-and-operations/04-troubleshooting.md)

---

← Prev: [04 — Profiling and Performance](04-profiling-and-performance.md) · [Module 08 index](README.md) · Next module: [09 — Monitoring & Operations](../09-monitoring-and-operations/README.md) →
