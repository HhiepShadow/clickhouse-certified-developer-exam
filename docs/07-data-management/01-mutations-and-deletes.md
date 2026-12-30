# 01 — Mutations & Deletes

> Module: 07-data-management | Difficulty: Advanced | Exam weight: High

## 1. Concept

ClickHouse stores data in immutable **parts**. Because parts cannot be edited in place, changing or
deleting rows requires **rewriting** the affected parts — this is a **mutation**. Mutations are
correct but expensive: they are asynchronous, they rewrite entire parts, and they compete with normal
merges.

There are three progressively cheaper ways to remove data:

| Mechanism | Statement | Cost | Granularity |
| --- | --- | --- | --- |
| **Mutation (heavyweight)** | `ALTER TABLE ... DELETE/UPDATE` | High (rewrites parts) | Row-level |
| **Lightweight delete** | `DELETE FROM ... WHERE` | Low (marks rows) | Row-level |
| **Partition op** | `DROP PARTITION` / `DETACH PARTITION` | Very low (file ops) | Partition |

The exam loves the contrast: **if the condition maps to whole partitions, prefer `DROP PARTITION`** —
it is nearly instantaneous and does not rewrite data.

## 2. Syntax & Key APIs

Heavyweight mutation (rewrites parts):

```sql
-- Delete rows
ALTER TABLE don_hang DELETE WHERE city = 'Da Nang';

-- Update rows
ALTER TABLE don_hang UPDATE unit_price = unit_price + 1000 WHERE product = 'Tra sua';

-- Wait for completion synchronously (0/1/2)
ALTER TABLE don_hang DELETE WHERE quantity = 0 SETTINGS mutations_sync = 1;
```

Lightweight delete (marks rows as deleted, filters on read/merge):

```sql
DELETE FROM don_hang WHERE order_time < '2026-01-01';
```

Partition operations (the cheapest option):

```sql
ALTER TABLE don_hang DROP PARTITION '202601';        -- remove entire partition
ALTER TABLE don_hang DETACH PARTITION '202601';      -- move aside, keep on disk
ALTER TABLE don_hang ATTACH PARTITION '202601';      -- bring it back
ALTER TABLE don_hang TRUNCATE;                       -- remove ALL rows, keep table
```

Monitor mutations:

```sql
SELECT database, table, command, is_done, latest_fail_reason,
       parts_to_do, create_time
FROM system.mutations
WHERE is_done = 0
ORDER BY create_time DESC;
```

Kill a running mutation:

```sql
KILL MUTATION WHERE mutation_id = '<mutation_id>';
```

## 3. Worked Examples

`mutations_sync` values:

- `0` (default) — return immediately, mutation runs in background.
- `1` — wait until the mutation finishes **on the current replica only**.
- `2` — wait until it finishes on **all replicas** (replicated tables).

```sql
-- Enqueue then verify
ALTER TABLE don_hang UPDATE quantity = 1 WHERE quantity > 10;

SELECT mutation_id, command, is_done
FROM system.mutations
WHERE table = 'don_hang';
```

Lightweight delete behavior:

```sql
DELETE FROM don_hang WHERE city = 'TP HCM';

-- The rows still exist in parts until cleanup, guarded by a _row_exists mask.
SELECT count() FROM don_hang;   -- count excludes deleted rows
```

Compare with partition drop — reorder the table by month first, then drop by partition:

```sql
-- Assuming PARTITION BY toYYYYMM(order_time)
ALTER TABLE don_hang DROP PARTITION '202601';   -- instant, no rewrite
```

## 4. Tips & Tricks

- Prefer **partition-level** operations when a delete condition aligns with the partition key.
- Use **lightweight `DELETE FROM`** for occasional row deletes; it is far cheaper than a mutation.
- Reserve heavyweight mutations for genuine updates or non-partition-aligned deletes, and run them at
  low-traffic times.
- `mutations_sync = 2` is useful when a subsequent step depends on replication catching up.
- Batch many row changes into **one** mutation with a single `WHERE`; many small mutations cause a
  mutation queue backlog.
- Always check `system.mutations.parts_to_do` and `is_done` before assuming a mutation finished.

## 5. Common Pitfalls (Exam Traps)

- **Trap: "DELETE is instantaneous."** Mutations are asynchronous and rewrite parts; a large mutation
  can take a long time and temporarily increase disk usage.
- **Trap: confusing `DELETE FROM` with a mutation.** Lightweight delete does **not** rewrite parts; it
  marks rows and defers cleanup. It is not the same code path as `ALTER ... DELETE`.
- **Trap: `DROP PARTITION` needs a partition key.** It only works if the table is partitioned and you
  can express the target as a partition value.
- **Trap: `TRUNCATE` vs `DROP`.** `TRUNCATE` empties the table but keeps the schema; `DROP TABLE`
  removes the schema too.
- **Trap: mutations do not preserve duplicates/order semantics you expect.** They rewrite parts, and
  the physical `ORDER BY` range of a part is rewritten wholesale.
- **Trap: lightweight deletes accumulate.** Heavy use builds up `_row_exists` masks that only merges
  clean out, so they are not "free" forever.

## 6. Hands-on Lab

Use the repo's `don_hang` table (assume `PARTITION BY toYYYYMM(order_time)` for the partition steps).

```sql
-- 1. Lightweight delete: remove an obvious bad batch
DELETE FROM don_hang WHERE quantity = 0;

-- 2. Heavyweight mutation: reprice everything
ALTER TABLE don_hang UPDATE unit_price = round(unit_price * 1.1)
SETTINGS mutations_sync = 1;

-- 3. Watch it
SELECT command, is_done, parts_to_do FROM system.mutations
WHERE table = 'don_hang';

-- 4. Partition drop (cheapest)
SELECT DISTINCT partition FROM system.parts
WHERE table = 'don_hang' AND active ORDER BY partition;

ALTER TABLE don_hang DROP PARTITION '202601';

-- 5. Compare
SELECT count() FROM don_hang;
```

## 7. Practice Exam Questions (with answers)

> **Exam-style practice questions — not leaked or official exam content.**

**Q1.** Which delete mechanism is cheapest when the condition matches a whole partition?
A) `ALTER TABLE ... DELETE`  B) `DELETE FROM`  C) `ALTER TABLE ... DROP PARTITION`  D) `TRUNCATE`
**Answer: C.** Dropping a partition is a file-level operation with no rewrite.

**Q2.** `mutations_sync = 2` means…
A) Fire-and-forget  B) Wait on the current replica  C) Wait on all replicas  D) Disable the mutation
**Answer: C.** `2` waits for all replicas to complete the mutation.

**Q3.** Where do you monitor an in-flight mutation?
A) `system.parts`  B) `system.mutations`  C) `system.merges`  D) `system.processes`
**Answer: B.** `system.mutations` shows command, progress, and `is_done`.

**Q4.** What is true about `DELETE FROM don_hang WHERE ...`?
A) Rewrites all parts immediately  B) Marks rows for deletion and defers cleanup
C) Drops a partition  D) Requires a mutation
**Answer: B.** It is a lightweight delete using a `_row_exists` mask.

**Q5.** Difference between `TRUNCATE` and `DROP`?
A) Same thing  B) `TRUNCATE` empties rows but keeps the table; `DROP` removes the table
C) `DROP` keeps data  D) `TRUNCATE` drops partitions only
**Answer: B.** `TRUNCATE` is a row-level clear; `DROP` removes the object entirely.

**Q6.** You need to remove a partition's data but may need it back later. Use…
A) `DROP PARTITION`  B) `DETACH PARTITION`  C) `DELETE FROM`  D) `TRUNCATE`
**Answer: B.** `DETACH` moves the partition aside on disk so `ATTACH` can restore it.

**Q7.** Why can a large mutation temporarily increase disk usage?
A) It copies the whole cluster  B) It rewrites parts, so old and new versions coexist until cleanup
C) It enables replication  D) It adds TTL
**Answer: B.** Rewriting parts creates new parts before the old ones are removed.

## 8. References

- Official docs: *ALTER TABLE ... DELETE/UPDATE (mutations)* — `https://clickhouse.com/docs/en/sql-reference/statements/alter/delete`
- Official docs: *DELETE statement (lightweight)* — `https://clickhouse.com/docs/en/sql-reference/statements/delete`
- Official docs: *system.mutations* — `https://clickhouse.com/docs/en/operations/system-tables/mutations`
- Related topics: [02-ttl.md](02-ttl.md), [04-backups-and-partition-ops.md](04-backups-and-partition-ops.md)
