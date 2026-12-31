# 04 — Backups & Partition Operations

> Module: 07-data-management | Difficulty: Intermediate | Study priority: Medium

## 1. Concept

Two operational capabilities keep data safe and mobile:

1. **Backups** — `BACKUP`/`RESTORE` (server-side, destination = Disk/S3/File) and `FREEZE` (a
   lightweight, filesystem-level snapshot of parts). The external **`clickhouse-backup`** tool wraps
   these for scheduled, incremental backups.
2. **Partition operations** — `DETACH`/`ATTACH`, `DROP`, `MOVE PARTITION TO TABLE`. These manipulate
   whole partitions as units, which is the cheapest way to move or remove large volumes of data.

Both rest on the same fact: a MergeTree table is a set of **partitions**, each made of **parts**. You
can move or copy entire partitions between tables **without re-processing rows** as long as the schemas
match.

## 2. Syntax & Key APIs

BACKUP / RESTORE (destination can be `Disk('name', 'path')`, `S3(...)`, or `File('path')`):

```sql
-- Full table backup to an S3 bucket
BACKUP TABLE don_hang
TO S3('https://<bucket>.s3.amazonaws.com/backups/don_hang', '<key>', '<secret>');

-- Restore (optionally under a new name)
RESTORE TABLE don_hang
FROM S3('https://<bucket>.s3.amazonaws.com/backups/don_hang', '<key>', '<secret>');

-- Database / whole-server backup
BACKUP DATABASE default TO Disk('backups', 'db_default.zip');
```

FREEZE (create a hard-link snapshot of the table's parts):

```sql
ALTER TABLE don_hang FREEZE;                       -- snapshot the whole table
ALTER TABLE don_hang FREEZE PARTITION '202601';    -- snapshot one partition
-- Resulting hard links live under the server's shadow directory.
```

Partition operations:

```sql
ALTER TABLE don_hang DETACH PARTITION '202601';              -- keep aside, remove from table
ALTER TABLE don_hang ATTACH PARTITION '202601';              -- re-add it
ALTER TABLE don_hang DROP PARTITION '202601';                -- remove permanently
ALTER TABLE don_hang MOVE PARTITION '202601' TO TABLE don_hang_archive;  -- relocate
```

## 3. Worked Examples

Copy a partition between two identical tables (cheap "archival"):

```sql
CREATE TABLE don_hang_archive AS don_hang;    -- same schema, same partition key

ALTER TABLE don_hang
    MOVE PARTITION '202601' TO TABLE don_hang_archive;

-- Verify the moved rows
SELECT count() FROM don_hang_archive WHERE toYYYYMM(order_time) = 202601;
```

Backup a single table to a local disk (requires a configured `backups` disk):

```sql
BACKUP TABLE don_hang TO Disk('backups', 'don_hang_202601.zip');
RESTORE TABLE don_hang FROM Disk('backups', 'don_hang_202601.zip');
```

FREEZE + external copy (the classic pre-Cloud backup pattern):

```sql
ALTER TABLE don_hang FREEZE;
-- Then copy the shadow directory (created by FREEZE) with rsync/S3 sync, e.g.:
-- rsync -a /var/lib/clickhouse/shadow/ s3://<bucket>/shadow/
```

`clickhouse-backup` (external tool) for scheduled backups:

```bash
clickhouse-backup create daily_20260101
clickhouse-backup list
clickhouse-backup restore daily_20260101
```

## 4. Tips & Tricks

- Prefer **`MOVE PARTITION`** over `INSERT ... SELECT` for archival; it moves parts without parsing.
- `DETACH` + `ATTACH` is reversible and fast — ideal for temporarily removing a partition.
- `FREEZE` is very cheap (hard links, not copies) and creates a consistent snapshot of the current
  parts; combine it with an off-host copy for real durability.
- `BACKUP`/`RESTORE` supports **incremental** and **destination-agnostic** targets (Disk/S3/File);
  `ASYNC` and `SETTINGS` are available for large jobs.
- ClickHouse Cloud handles backups automatically; on self-managed clusters use `clickhouse-backup` or
  `BACKUP` on a schedule.
- After `RESTORE` into a replicated table, ClickHouse re-establishes replication state automatically.

## 5. Common Pitfalls (Exam Traps)

- **Trap: `FREEZE` is a backup.** It is a **local** snapshot of parts (hard links). If the host is lost,
  the snapshot is lost — you must copy it off-box.
- **Trap: `BACKUP` ≠ filesystem copy.** `BACKUP` is a logical, consistent, restorable operation;
  copying raw table files is unsafe.
- **Trap: moving partitions across mismatched schemas.** `MOVE PARTITION TO TABLE` requires the target
  to have a compatible schema and partition key.
- **Trap: `DETACH` keeps data.** `DETACH` moves the partition aside (recoverable); `DROP` deletes it.
- **Trap: partition identifiers are typed.** `'202601'` vs `202601` — a wrong format silently matches
  nothing or errors.
- **Trap: assuming `RESTORE` overwrites.** By default it errors if the target exists; use explicit
  options to replace.

## 6. Hands-on Lab

Freeze and back up the repo's `don_hang`, then exercise partition operations.

```sql
-- 1. Cheap snapshot of the current parts
ALTER TABLE don_hang FREEZE;

-- 2. Logical backup to a configured disk
BACKUP TABLE don_hang TO Disk('backups', 'don_hang.zip');

-- 3. Inspect partitions
SELECT DISTINCT partition FROM system.parts
WHERE table='don_hang' AND active ORDER BY partition;

-- 4. Detach / attach reversibly
ALTER TABLE don_hang DETACH PARTITION '202601';
SELECT count() FROM don_hang;                    -- rows from that partition are gone
ALTER TABLE don_hang ATTACH PARTITION '202601';
SELECT count() FROM don_hang;                    -- restored

-- 5. Move a partition to an archive table
CREATE TABLE don_hang_archive AS don_hang;
ALTER TABLE don_hang MOVE PARTITION '202601' TO TABLE don_hang_archive;

-- 6. Restore from backup if needed
-- RESTORE TABLE don_hang FROM Disk('backups', 'don_hang.zip');
```

## 7. Practice Exam Questions (with answers)

> **Exam-style practice questions — not leaked or official exam content.**

**Q1.** Which statement moves an entire partition to another table without reprocessing rows?
A) `INSERT ... SELECT`  B) `ALTER TABLE ... MOVE PARTITION TO TABLE`  C) `BACKUP`  D) `FREEZE`
**Answer: B.** `MOVE PARTITION TO TABLE` relocates parts directly.

**Q2.** `ALTER TABLE ... FREEZE` produces…
A) A remote backup  B) A local hard-link snapshot of current parts  C) A SQL dump  D) A dictionary
**Answer: B.** FREEZE makes cheap local hard links; copy them off-host for durability.

**Q3.** Which is a reversible partition operation?
A) `DROP PARTITION`  B) `TRUNCATE`  C) `DETACH PARTITION`  D) `DELETE FROM`
**Answer: C.** `DETACH` moves the partition aside; `ATTACH` restores it.

**Q4.** What does `BACKUP ... TO S3(...)` do?
A) Freezes parts locally  B) Writes a consistent, restorable backup to object storage
C) Replicates to a replica  D) Drops partitions
**Answer: B.** `BACKUP` is a logical, destination-agnostic, restorable operation.

**Q5.** Which external tool provides scheduled/incremental ClickHouse backups?
A) `clickhouse-local`  B) `clickhouse-backup`  C) `clickhouse-keeper`  D) `clickhouse-pulse`
**Answer: B.** `clickhouse-backup` wraps the backup mechanics for automation.

**Q6.** Difference between `DETACH PARTITION` and `DROP PARTITION`?
A) None  B) `DETACH` keeps the partition (recoverable), `DROP` removes it permanently
C) `DROP` is reversible  D) `DETACH` deletes rows only
**Answer: B.** `DETACH` is reversible via `ATTACH`; `DROP` is destructive.

**Q7.** Why copy a FREEZE snapshot off the host?
A) To compress it  B) Because FREEZE is a local hard-link snapshot, lost if the host is lost
C) To enable TTL  D) To deduplicate
**Answer: B.** Durability requires moving the snapshot to separate storage.

## 8. References

- Official docs: *BACKUP and RESTORE* — `https://clickhouse.com/docs/en/operations/backup`
- Official docs: *ALTER TABLE ... PARTITION (DETACH/ATTACH/DROP/MOVE)* — `https://clickhouse.com/docs/en/sql-reference/statements/alter/partition`
- Official docs: *FREEZE* — `https://clickhouse.com/docs/en/sql-reference/statements/alter/partition#freeze-partition`
- `clickhouse-backup` — `https://github.com/Altinity/clickhouse-backup`
- Related topics: [01-mutations-and-deletes.md](01-mutations-and-deletes.md), [02-ttl.md](02-ttl.md)
