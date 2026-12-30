# Parts and Merges

> Module: 08-internals-and-optimization | Difficulty: Intermediate | Exam weight: High

## 1. Concept

A `MergeTree` table is **not** a single file. It is a directory on disk that accumulates **data parts** over time.

- Every `INSERT` (or the flush of a buffered insert) writes a **completely new immutable part**: rows sorted by `ORDER BY` (within the partition), one **column file** per column, plus metadata and index files.
- Rows are first split by **partition** (`PARTITION BY`). Each part belongs to exactly one partition.
- A background thread pool continuously **merges** small parts into larger ones (hence "MergeTree"). Merging is a `k-way merge` of sorted streams — it never re-reads the whole table.
- Parts are **immutable**: a merge produces a *new* part and marks the input parts **inactive**; the old parts are deleted after a delay (`old_parts_lifetime`).

Two lifecycle states matter:

| State | Meaning |
| --- | --- |
| **Active** (`active = 1`) | Part is part of the current table state and is read by queries. |
| **Inactive** (`active = 0`) | Part has been merged/replaced/dropped; kept only so concurrent queries can finish, then removed. |

`system.parts` only reports parts *visible* to the current node (including inactive snapshots). Queries read **only active parts**.

## 2. Syntax & Key APIs

```sql
-- Create a MergeTree table (the storage unit that owns parts).
CREATE TABLE don_hang
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(order_time)   -- one partition per month
ORDER BY (city, order_time)         -- primary/sorting key -> parts are sorted
SETTINGS index_granularity = 8192;  -- rows per granule (see 02-marks-and-granules)

-- Force a merge of many small parts into one (per partition).
OPTIMIZE TABLE don_hang FINAL;

-- Force a merge of a single partition only.
OPTIMIZE TABLE don_hang PARTITION '202601' FINAL;
```

```sql
-- The parts catalogue: one row per part (inactive rows included until removed).
SELECT
    partition,
    name,
    part_type,            -- 'Wide' or 'Compact'
    active,
    level,                -- merge depth: 0 = freshly inserted, 1 = 2 parts merged, ...
    rows,
    bytes_on_disk,
    marks,
    formatReadableSize(bytes_on_disk) AS size
FROM system.parts
WHERE database = currentDatabase() AND table = 'don_hang'
ORDER BY partition, level, name;
```

```sql
-- Per-column physical footprint inside each active part.
SELECT
    part_name,
    column,
    sum(rows)              AS rows,
    sum(column_bytes)      AS bytes,
    formatReadableSize(sum(column_bytes)) AS size
FROM system.parts_columns
WHERE database = currentDatabase() AND table = 'don_hang' AND active
GROUP BY part_name, column
ORDER BY bytes DESC;
```

```sql
-- How many parts per partition (a quick health check).
SELECT partition, count() AS parts, sum(rows) AS rows
FROM system.parts
WHERE database = currentDatabase() AND table = 'don_hang' AND active
GROUP BY partition
ORDER BY parts DESC;
```

## 3. Worked Examples

### 3.1 Insert creates a part; merge combines them

```sql
INSERT INTO don_hang VALUES
  (1, '2026-01-01 08:00:00', 'Ha Noi', 'Banh mi', 4, 25000),
  (2, '2026-01-01 08:30:00', 'Da Nang','Ca phe',  2, 35000);

-- Immediately after the insert at least one new active part exists.
SELECT name, level, rows, active FROM system.parts
WHERE table = 'don_hang' AND active ORDER BY level;
```

Each `INSERT` produces a part at `level = 0`. A background merge of two level-0 parts yields a level-1 part.

### 3.2 Where a merge happens

```sql
-- Watch merges in progress (real-time view).
SELECT
    database, table, partition_id,
    round(elapsed)          AS sec,
    progress,               -- 0..1
    num_parts,              -- input parts
    formatReadableSize(total_size_bytes_compressed) AS size
FROM system.merges
ORDER BY elapsed DESC;
```

If you see a constant stream of tiny merges, inserts are too small — batch them (see Pitfalls).

### 3.3 Compact vs wide parts

Small parts are written as **Compact** (all columns in a single file) and larger ones as **Wide** (one file per column). The thresholds are:

- `min_bytes_for_wide_part` (default `10485760` = 10 MiB)
- `min_rows_for_wide_part` (default `0`)

```sql
SELECT name, part_type, rows, formatReadableSize(bytes_on_disk) AS size
FROM system.parts
WHERE table = 'don_hang' AND active
ORDER BY rows DESC;
```

## 4. Tips & Tricks

- **Batch inserts.** Aim for parts that trigger wide-part formatting; thousands of rows per insert is normal, hundreds of thousands is often better. Small parts are the single most common source of production pain.
- **Let merges run.** `OPTIMIZE ... FINAL` rewrites data (I/O cost) and is meant for exceptional cases, not a routine "defragment".
- **Partitions should not explode.** `PARTITION BY toYYYYMM(...)` keeps a bounded number of partitions; partitioning by a high-cardinality key (`order_id`) creates one part per value and is an anti-pattern.
- **`level` is a proxy for merge depth**, not quality. A high `level` just means many merges happened.
- **Replication** reuses the same model: a part is written once and downloaded by replicas (see Module 11).

## 5. Common Pitfalls (Exam Traps)

- **"Each INSERT appends rows to one file."** Wrong. Each INSERT materialises a **new part**; there is no in-place append.
- **`system.parts` counts inactive parts.** Filter with `active = 1` when reporting table size, otherwise numbers are inflated right after merges.
- **Too many parts → `TOO_MANY_PARTS`.** Triggered when a partition exceeds `parts_to_throw_insert` (default `3000`). Root cause: high insert rate with tiny batches, or a bad partition key. Fixes: batch inserts, reduce partition cardinality, increase parts thresholds (last resort), use asynchronous insert settings.
- **`OPTIMIZE ... FINAL` on a huge table blocks merges** and can be very expensive; the exam often presents it as a "but is it a good idea?" trap.
- **`max_bytes_to_merge_at_max_space_in_pool`** (default `150 GiB`) caps the size of a single merged part. Parts above it are never merged further (`level` plateaus).

## 6. Hands-on Lab

Goal: observe parts and merges on the lab the `don_hang` table.

```python
# lab_08_01.py — requires clickhouse_connect and .env (HOST / USER_NAME / PASSWORD).
import os, clickhouse_connect
from dotenv import load_dotenv
load_dotenv()

# Connect to ClickHouse Cloud over HTTPS.
client = clickhouse_connect.get_client(
    host=os.getenv("HOST"), user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"), secure=True,
)

# Trigger many tiny inserts to create many small parts.
for i in range(20):
    client.insert("don_hang", [[10_000 + i, "2026-02-01 08:00:00", "Ha Noi", "Banh mi", 1, 25000]],
                  column_names=["order_id","order_time","city","product","quantity","unit_price"])

# Count active parts for the new partition.
print(client.query(
    "SELECT count() AS parts FROM system.parts "
    "WHERE table='don_hang' AND active AND partition='202602'"
).result_set)

# Merge them, wait, then recount.
client.command("OPTIMIZE TABLE don_hang PARTITION '202602' FINAL")
print(client.query(
    "SELECT count() AS parts, sum(rows) AS rows FROM system.parts "
    "WHERE table='don_hang' AND active AND partition='202602'"
).result_set)
```

**Expected result:** part count drops from ~20 to 1 after the `OPTIMIZE`, `rows` stays constant.

## 7. Practice Exam Questions (with answers)

> ⚠️ These are **original, exam-style** questions, not leaked exam content.

**Q1.** What does a `MergeTree` table physically create on every `INSERT`?
A. New rows appended to the single `data.bin` file.
B. A new immutable data part in the target partition.
C. A new partition directory that replaces the old one.
D. A shadow copy used for replication.
**Answer: B.** Inserts create new parts; parts are immutable and merged in the background. *A is OLTP thinking; C confuses partitions with parts; D is replication, a separate concept.*

**Q2.** Which `system.parts` column distinguishes a part that is still read by queries from one that is not?
**Answer:** `active` (`1` = current, `0` = inactive/merged-out).

**Q3.** A table receives 5 000 single-row inserts per second and throws `TOO_MANY_PARTS`. What is the **best** fix?
A. Run `OPTIMIZE ... FINAL` every second.
B. Batch inserts into larger chunks and/or use `async_insert`.
C. Set `parts_to_throw_insert = 10_000_000`.
D. Partition by `order_id`.
**Answer: B.** Batching reduces part creation rate. *A fights the symptom; C hides the problem and worsens merge pressure; D multiplies partitions to the point of obscurity.*

**Q4.** What is the default value of `index_granularity` for a `MergeTree` table?
**Answer:** `8192` rows per granule (mark).

**Q5.** True/False: `OPTIMIZE TABLE ... FINAL` guarantees the table becomes a single part.
**Answer:** **False.** It requests merges down to a single part *per partition*, but if a part exceeds `max_bytes_to_merge_at_max_space_in_pool` (default `150 GiB`) it will not be merged further.

**Q6.** Which two settings decide whether a new part is stored **Wide** vs **Compact**?
**Answer:** `min_bytes_for_wide_part` and `min_rows_for_wide_part`.

**Q7.** After a merge, the input parts still appear in `system.parts` for a while. Why?
**Answer:** They are marked **inactive** and retained until `old_parts_lifetime` elapses, so in-flight queries that started before the merge can keep reading them.

**Q8.** Which `system` table shows merges that are currently **running**?
**Answer:** `system.merges` (contains `progress`, `num_parts`, `elapsed`, ...).

## 8. References

- [ClickHouse docs — MergeTree engine](https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/mergetree)
- [ClickHouse docs — system.parts](https://clickhouse.com/docs/en/operations/system-tables/parts)
- [ClickHouse docs — system.merges](https://clickhouse.com/docs/en/operations/system-tables/merges)
- Related: [02-marks-and-granules.md](02-marks-and-granules.md), [09/01-system-tables.md](../09-monitoring-and-operations/01-system-tables.md)

---

← [Module 08 index](README.md) · Next: [02 — Marks and Granules](02-marks-and-granules.md) →
