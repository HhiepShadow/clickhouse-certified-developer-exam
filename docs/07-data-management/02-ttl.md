# 02 — TTL (Time To Live)

> Module: 07-data-management | Difficulty: Advanced | Study priority: High

## 1. Concept

**TTL** (time-to-live) automatically expires or moves data once it ages past a threshold. TTL is
declared as an expression that evaluates to a `Date`/`DateTime`; when "now" passes that value, the
action applies. TTL can:

- **Delete** rows (`TTL expr DELETE`).
- **Move** rows/columns to another **disk or volume** (tiered storage, `TTL expr TO DISK/VOLUME`).
- **Aggregate** rows before deletion (`TTL expr GROUP BY ... SET ...`).

The critical mental model:

> TTL is applied **during merges**, not continuously. A row that is "expired" by wall-clock time is
> only physically removed when a merge rewrites its part. So TTL deletion is **eventually
> consistent**, controlled by merge frequency and `merge_with_ttl_timeout`.

TTL can be defined on a **whole table** (rows) or on a **single column** (column value reset to
default once aged).

## 2. Syntax & Key APIs

Table-level TTL (delete old rows):

```sql
CREATE TABLE don_hang (
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
) ENGINE = MergeTree
ORDER BY (city, order_time)
TTL order_time + INTERVAL 90 DAY DELETE;
```

Column-level TTL (reset a column's value after it ages):

```sql
CREATE TABLE users (
    id       UInt32,
    email    String,
    last_seen DateTime TTL last_seen + INTERVAL 1 YEAR   -- reset to default after 1y
) ENGINE = MergeTree ORDER BY id;
```

Tiered storage (move cold data to a slower disk/volume):

```sql
-- Disks/volumes are defined in config.xml; assume a 'cold' volume exists
ALTER TABLE don_hang
    MODIFY TTL order_time + INTERVAL 30 DAY TO VOLUME 'cold',
               order_time + INTERVAL 365 DAY DELETE;
```

Add or change TTL on an existing table:

```sql
ALTER TABLE don_hang MODIFY TTL order_time + INTERVAL 90 DAY DELETE;

-- Force an immediate re-evaluation (otherwise wait for merges)
ALTER TABLE don_hang MATERIALIZE TTL;
```

`GROUP BY` TTL (aggregate before dropping the raw rows):

```sql
CREATE TABLE events (
    d     Date,
    city  String,
    n     UInt64
) ENGINE = MergeTree ORDER BY d
TTL d + INTERVAL 30 DAY GROUP BY d, city SET n = sum(n)
              DELETE;
```

Relevant settings:

| Setting | Meaning |
| --- | --- |
| `merge_with_ttl_timeout` | Min seconds between TTL merges (default 14400) |
| `ttl_only_drop_parts` | `1` = drop a whole part instead of rewriting (≥19.x) |

## 3. Worked Examples

Define TTL at creation and verify the rules in metadata:

```sql
CREATE TABLE don_hang (
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
) ENGINE = MergeTree
ORDER BY (city, order_time)
TTL order_time + INTERVAL 90 DAY DELETE;

SELECT name, engine_full, ttl FROM system.tables WHERE name = 'don_hang';
```

Inspect TTL-driven deletes through merges:

```sql
-- After aged rows exist and a TTL merge fires:
SELECT count() FROM don_hang;                       -- aged rows gone
SELECT * FROM system.parts WHERE table='don_hang';  -- fewer/rewritten parts
```

`ttl_only_drop_parts = 1` optimization (whole part expires → just delete the part):

```sql
ALTER TABLE don_hang MODIFY SETTING ttl_only_drop_parts = 1;
```

## 4. Tips & Tricks

- Set `ttl_only_drop_parts = 1` so fully-expired parts are dropped instead of rewritten — much cheaper.
- Align the TTL interval with the **partition granularity** so whole partitions can be dropped.
- Tiered storage is the tool for cost control: hot on NVMe (`ttl ... TO VOLUME 'hot'`), cold on S3
  (`ttl ... TO VOLUME 'cold'`), then `DELETE`.
- `ALTER TABLE ... MATERIALIZE TTL` forces a one-off application without waiting for merges — useful in
  labs, expensive in production.
- Tune `merge_with_ttl_timeout` lower for near-real-time expiry, higher to reduce merge pressure.
- TTL expressions can be any deterministic expression returning `Date`/`DateTime` (e.g.,
  `order_time + INTERVAL 1 YEAR`).

## 5. Common Pitfalls (Exam Traps)

- **Trap: "TTL deletes immediately at the boundary."** It deletes **during merges**; there can be a
  large delay. Do not use TTL for hard compliance deadlines.
- **Trap: forgetting `DELETE`.** `TTL expr TO VOLUME 'cold'` only *moves* data; you need a second TTL
  with `DELETE` to actually remove it.
- **Trap: column TTL ≠ row TTL.** A column TTL resets the column value to its default (e.g., empty
  string/0); it does not delete the row.
- **Trap: `GROUP BY` TTL only supports a limited set of aggregate functions.**
- **Trap: TTL to a disk/volume requires that disk/volume to be configured**; otherwise the `ALTER`
  fails.
- **Trap: assuming TTL runs on a timer.** It is merge-driven; a table that is never merged never
  applies TTL.

## 6. Hands-on Lab

Add a TTL to `don_hang`, force materialization, and observe the effect.

```sql
-- 1. Attach a TTL that expires rows 90 days after order_time
ALTER TABLE don_hang MODIFY TTL order_time + INTERVAL 90 DAY DELETE;

-- 2. Confirm it is recorded
SELECT name, ttl FROM system.tables WHERE name = 'don_hang';

-- 3. Add a deliberate opt-in optimization
ALTER TABLE don_hang MODIFY SETTING ttl_only_drop_parts = 1;

-- 4. Force evaluation now (lab only)
ALTER TABLE don_hang MATERIALIZE TTL;

-- 5. Observe partitions / rows
SELECT count() FROM don_hang;
SELECT DISTINCT partition FROM system.parts WHERE table='don_hang' AND active;
```

Tiered-storage variant (requires a configured `cold` volume):

```sql
ALTER TABLE don_hang
    MODIFY TTL order_time + INTERVAL 30 DAY TO VOLUME 'cold',
               order_time + INTERVAL 365 DAY DELETE;
```

## 7. Practice Exam Questions (with answers)

> **Exam-style practice questions — not leaked or official exam content.**

**Q1.** When is TTL actually applied to data?
A) Immediately at the boundary  B) Continuously by a scheduler  C) During merges  D) On `SELECT`
**Answer: C.** TTL is merge-driven; expiry is eventually consistent.

**Q2.** Which clause makes tiered TTL also *remove* data after moving it?
A) `TO DISK` alone  B) A second `TTL ... DELETE`  C) `MATERIALIZE TTL`  D) `ttl_only_drop_parts`
**Answer: B.** Moving to a volume preserves the data; a separate `DELETE` TTL is needed to purge it.

**Q3.** What does a **column** TTL do?
A) Deletes the row  B) Moves the column to another disk  C) Resets the column's value to default after
it ages  D) Recompresses the column
**Answer: C.** Column TTL replaces the aged value with the column default.

**Q4.** Which setting makes a fully-expired part be dropped rather than rewritten?
A) `merge_with_ttl_timeout`  B) `ttl_only_drop_parts`  C) `insert_deduplicate`  D) `max_bytes_to_merge`
**Answer: B.** `ttl_only_drop_parts = 1` enables whole-part drops.

**Q5.** How do you force TTL to apply now instead of waiting for merges?
A) `OPTIMIZE TABLE ... FINAL`  B) `ALTER TABLE ... MATERIALIZE TTL`  C) `SYSTEM FLUSH LOGS`  D) `SYSTEM RELOAD`
**Answer: B.** `MATERIALIZE TTL` re-evaluates and applies TTL immediately.

**Q6.** `merge_with_ttl_timeout` controls…
A) How long data lives  B) The minimum interval between TTL merges  C) Replication lag  D) Cache size
**Answer: B.** It throttles how often TTL merges run.

**Q7.** A `TTL expr GROUP BY ...` clause is used to…
A) Deduplicate rows  B) Aggregate rows before deletion  C) Partition data  D) Compress parts
**Answer: B.** It rolls up old rows via the grouped aggregates, then deletes the originals.

## 8. References

- Official docs: *TTL* — `https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/mergetree#table_engine-mergetree-ttl`
- Official docs: *Storing data on multiple volumes (tiered storage)* — `https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/mergetree#table_engine-mergetree-multiple-volumes`
- Related topics: [01-mutations-and-deletes.md](01-mutations-and-deletes.md), [04-backups-and-partition-ops.md](04-backups-and-partition-ops.md)
