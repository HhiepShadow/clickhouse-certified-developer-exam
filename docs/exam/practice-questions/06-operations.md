# Practice Bank 06 — Operations, Management & Security

> 10 **original, exam-style** questions (not real exam content). Topics: system tables,
> `query_log`, mutations, TTL, dictionaries, RBAC, troubleshooting.
> Cover the answer, attempt it, then compare.

---

### Q1. Which system table lists the currently **running** queries?

A. `system.query_log`
B. `system.processes`
C. `system.metrics`
D. `system.parts`

**Answer:** **B. `system.processes`.** It shows queries executing right now (equivalent to
`SHOW PROCESSLIST`), including elapsed time, memory, and the user — useful for finding long-running
or runaway queries and killing them with `KILL QUERY`. `system.query_log` only contains
query events including **completed** queries (and is itself populated asynchronously).

---

### Q2. What does `system.query_log` contain, and what does `type` distinguish?

A. Only errors
B. Logged query events, including starts and completions. `type` distinguishes `QueryStart` / `QueryFinish` / `Exception*` events
C. The table schema
D. Cluster topology

**Answer:** **B.** `query_log` stores one row per logged event: `QueryStart`, `QueryFinish`,
`ExceptionBeforeStart`, `ExceptionWhileProcessing`. Use `type = 'QueryFinish'` to analyze
performance (`query_duration_ms`, `read_rows`, `read_bytes`, `memory_usage`). It is buffered, so
very recent queries may not appear yet.

---

### Q3. What is an `ALTER TABLE ... UPDATE` in ClickHouse?

A. An instantaneous in-place row update
B. An asynchronous **mutation** that rewrites affected parts
C. A query-time filter
D. A schema change only

**Answer:** **B.** `ALTER ... UPDATE`/`DELETE` create a **mutation** that asynchronously rewrites
the parts containing matching rows (potentially the whole part). It is heavy and not instant. Track
progress in `system.mutations`; set `mutations_sync = 1` to make the command wait. Do not use
mutations as a high-frequency update mechanism.

---

### Q4. Which statement about lightweight `DELETE FROM t WHERE ...` is correct?

A. It is the same as `ALTER TABLE t DELETE WHERE ...`
B. It marks matching rows as deleted (using a mask) and filters them at read time, without
   rewriting parts
C. It drops the entire partition
D. It cannot be used with MergeTree

**Answer:** **B.** Lightweight `DELETE FROM ... WHERE` (available in modern versions) records a
delete mask per part and applies it at query time — much faster than a full mutation, since parts
are not immediately rewritten. The rows are physically removed later during merges. It is
well-suited to occasional row removals but not to bulk data cleanup (use `ALTER ... DELETE` or
partition drops for that).

---

### Q5. (Short answer) Write a `TTL` clause that deletes rows older than 30 days at the table
level, and explain when it takes effect.

**Answer:**

```sql
ALTER TABLE events
  MODIFY TTL event_time + INTERVAL 30 DAY;
```

Rows whose `event_time` is more than 30 days in the past become eligible for deletion. TTL is
enforced during **background merges** (and by a periodic TTL merge), so expired rows are not
removed instantly — they disappear as eligible parts are merged. Variants include
`TTL d TO VOLUME 'cold'` (move to cheaper storage) and `TTL d GROUP BY k SET v = sum(v)`
(roll up old data).

---

### Q6. (Short answer) What is a ClickHouse dictionary, and how do you query one?

**Answer:** A dictionary is an in-memory (or SSD-cached) key→attribute lookup structure, ideal
for enriching facts with dimension data without a JOIN. Define it with `CREATE DICTIONARY ...`
specifying `PRIMARY KEY`, `SOURCE` (e.g. a table, HTTP, file), `LAYOUT` (`flat`, `hashed`,
`ssd_cache`, `complex_key_hashed`, …), and `LIFETIME(MIN MAX)`. Query with `dictGet`:

```sql
SELECT dictGet('city_dict', 'region', city_id) FROM events;
```

It supports automatic periodic reload and is far faster than a JOIN for small dimensions.

---

### Q7. (Short answer) Write the DDL to create a role and grant it read-only access to a single
table, then assign it to a user.

**Answer:**

```sql
CREATE ROLE reader;
GRANT SELECT ON analytics.events TO reader;
GRANT reader TO alice;
SET DEFAULT ROLE reader TO alice;
```

`GRANT SELECT ON analytics.events` scopes the privilege to that table only (least privilege).
`SET DEFAULT ROLE` makes it active automatically at login. Verify with `SHOW GRANTS FOR alice;`.
For column-level restriction, grant `SELECT(col_a, col_b) ON ...`; for row filtering, add a row
policy.

---

### Q8. (Short answer) How would you find the tables with the most parts, and why does that
matter?

**Answer:**

```sql
SELECT database, table, count() AS parts, sum(rows) AS rows
FROM system.parts
WHERE active
GROUP BY database, table
ORDER BY parts DESC
LIMIT 10;
```

A high active-part count signals too many small inserts (or over-partitioning), which stresses
merges and slows queries — beyond `parts_to_throw_insert` inserts are rejected. Remediation: batch
inserts, enable `async_insert`, coarsen `PARTITION BY`, or wait for/`OPTIMIZE` merges.

---

### Q9. (Short answer) A replicated table's inserts are queued but not being applied on one
replica. Which system tables would you inspect and what would you look for?

**Answer:** Check `system.replicas` for per-replica status: `is_readonly`, `queue_size`,
`absolute_delay`, and `last_queue_update`, plus `system.replication_queue` for individual queued
entries (`type`, `last_exception`, `num_tries`). A common cause is Keeper/ZooKeeper
unavailability or a large merge backlog (the replica can't keep up → `absolute_delay` grows). Also
check `system.errors`/logs. A replica in `readonly` mode indicates it has lost session with
Keeper or cannot fetch needed parts.

---

### Q10. (Short answer) Explain the safest way to remove old data you no longer need from a
large, partitioned table.

**Answer:** Prefer **dropping whole partitions** — `ALTER TABLE t DROP PARTITION <key>` (or
`DROP PARTITION ID '...'`) — because it deletes physical part directories instantly, with no
rewrite. If you cannot align partitions with the retention boundary, use `ALTER TABLE t DELETE
WHERE ...` (an asynchronous mutation) or a **`TTL`** for ongoing automatic expiry. Avoid
lightweight `DELETE` for bulk cleanup (it leaves masks and only removes rows during merges), and
never delete row-by-row with mutations at high frequency.

---

## Answer key summary

| Q | Answer |
| --- | --- |
| 1 | B — `system.processes` |
| 2 | B — finished queries; `type` = Start/Finish/Exception |
| 3 | B — asynchronous mutation rewriting parts |
| 4 | B — delete mask applied at read time |
| 5 | `MODIFY TTL <date> + INTERVAL 30 DAY` (applied on merges) |
| 6 | Key→attribute lookup; query with `dictGet` |
| 7 | `CREATE ROLE` + `GRANT SELECT ON db.tbl` + assign |
| 8 | Aggregate `system.parts` by table; signals too many parts |
| 9 | `system.replicas` + `system.replication_queue` |
| 10 | Drop partitions > mutation > TTL; avoid bulk lightweight delete |

---

[← Optimization](05-optimization.md) · [Practice index](README.md)
