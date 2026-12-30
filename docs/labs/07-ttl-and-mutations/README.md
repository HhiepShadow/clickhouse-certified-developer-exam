# Lab 07 — TTL & Mutations

> Exam domains: Data management | Difficulty: Intermediate | Estimated time: 45 min

## 1. Goal

Practise the data-lifecycle primitives of the "Data management" domain:

1. **Table `TTL`** — expire rows automatically at merge time,
2. **heavyweight mutations** — `ALTER TABLE … UPDATE / DELETE` and `system.mutations`,
3. **lightweight deletes** — `DELETE FROM`,
4. **partition operations** — `DETACH` / `ATTACH` / `DROP PARTITION`.

## 2. Prerequisites

- Lab 01 completed (`don_hang_lab` database exists).
- `don_hang.csv` at repo root; `orders` available.

## 3. Environment setup

```bash
cd /Users/mtt/Documents/devops/clickhouse
export HOST=$(grep '^HOST=' .env | cut -d= -f2-)
export PASSWORD=$(grep '^PASSWORD=' .env | cut -d= -f2-)

curl --user "default:${PASSWORD}" \
     --data-binary 'CREATE TABLE IF NOT EXISTS don_hang_lab.orders (order_id UInt32, order_time DateTime, city LowCardinality(String), product LowCardinality(String), quantity UInt8, unit_price UInt32) ENGINE = MergeTree ORDER BY (city, order_time)' \
     "https://${HOST}:8443"

curl --user "default:${PASSWORD}" \
     "https://${HOST}:8443/?query=INSERT%20INTO%20don_hang_lab.orders%20FORMAT%20CSVWithNames" \
     --data-binary @don_hang.csv
```

Key fact: **TTL is enforced during merges**, not on a wall-clock timer. A newly inserted (or newly
TTL-configured) part is only cleaned up when it is next merged — force it with `OPTIMIZE … FINAL`.

## 4. Step-by-step instructions

### Part A — Table TTL

#### Step 1 — A deterministic TTL demo table

```sql
CREATE TABLE IF NOT EXISTS don_hang_lab.orders_stale
(
    id UInt32,
    ts DateTime
)
ENGINE = MergeTree
ORDER BY id
TTL ts + INTERVAL 1 HOUR DELETE;

INSERT INTO don_hang_lab.orders_stale VALUES
    (1, now() - INTERVAL 2 DAY),   -- already expired
    (2, now() + INTERVAL 2 DAY);   -- still valid

SELECT count() AS rows FROM don_hang_lab.orders_stale;   -- 2: TTL not yet enforced
```

Force a merge so TTL runs:

```sql
OPTIMIZE TABLE don_hang_lab.orders_stale FINAL;

SELECT count() AS rows FROM don_hang_lab.orders_stale;   -- 1: expired row removed
```

#### Step 2 — TTL on real data (long retention)

```sql
CREATE TABLE IF NOT EXISTS don_hang_lab.orders_ttl_keep
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(order_time)
ORDER BY (city, order_time)
TTL order_time + INTERVAL 5 YEAR DELETE;      -- safe future horizon, keeps all rows

INSERT INTO don_hang_lab.orders_ttl_keep SELECT * FROM don_hang_lab.orders;
```

Inspect the TTL definition and the table's rows:

```sql
SHOW CREATE TABLE don_hang_lab.orders_ttl_keep;

SELECT count() AS rows FROM don_hang_lab.orders_ttl_keep;   -- 2000 (all retained)

ALTER TABLE don_hang_lab.orders_ttl_keep
    MODIFY TTL order_time + INTERVAL 2 YEAR DELETE;         -- change retention
```

> TTL actions include `DELETE`, `TO DISK`, `TO VOLUME`, `GROUP BY` and `RECOMPRESS`.
> Example tiering: move old data to cold storage in the background.

### Part B — Heavyweight mutations

Create a working copy of `orders` so we never destroy the shared table:

```sql
CREATE TABLE IF NOT EXISTS don_hang_lab.orders_mut AS don_hang_lab.orders;
TRUNCATE TABLE don_hang_lab.orders_mut;
INSERT INTO don_hang_lab.orders_mut SELECT * FROM don_hang_lab.orders;
```

#### Step 3 — `ALTER … UPDATE`

```sql
ALTER TABLE don_hang_lab.orders_mut
    UPDATE unit_price = unit_price * 2
    WHERE product = 'Ca phe';
```

#### Step 4 — Inspect `system.mutations`

```sql
SELECT mutation_id, command, is_done, parts_to_do, latest_fail_reason, create_time
FROM system.mutations
WHERE database = 'don_hang_lab' AND table = 'orders_mut'
ORDER BY create_time DESC
LIMIT 5;
```

`is_done = 1` means the mutation finished. Blocking variants exist:

```sql
ALTER TABLE don_hang_lab.orders_mut UPDATE unit_price = unit_price WHERE 1;   -- no-op

ALTER TABLE don_hang_lab.orders_mut
    UPDATE quantity = 0 WHERE 0
    SETTINGS mutations_sync = 1;    -- wait for completion instead of async
```

Verify the change and rewrite the mutation:

```sql
SELECT product, any(unit_price) AS price FROM don_hang_lab.orders_mut GROUP BY product ORDER BY product;
```

#### Step 5 — `ALTER … DELETE` (mutation delete)

```sql
ALTER TABLE don_hang_lab.orders_mut DELETE WHERE quantity = 5;
SELECT count() AS rows FROM don_hang_lab.orders_mut;      -- fewer than before
```

### Part C — Lightweight delete

`DELETE FROM` (availability 23.x+) marks rows with an internal `_row_exists` column and filters them out
without rewriting whole parts — much cheaper than a mutation.

```sql
DELETE FROM don_hang_lab.orders_mut WHERE city = 'Da Nang';

SELECT city, count() AS c FROM don_hang_lab.orders_mut GROUP BY city ORDER BY city;  -- no Da Nang
```

### Part D — Partition operations

```sql
-- 1. Inspect partitions
SELECT partition, count() AS parts, sum(rows) AS rows
FROM system.parts
WHERE database='don_hang_lab' AND table='orders_mut' AND active
GROUP BY partition ORDER BY partition;

-- 2. Detach a partition (moves it offline to /detached, cheap and reversible)
ALTER TABLE don_hang_lab.orders_mut DETACH PARTITION '202602';

SELECT count() AS rows_after_detach FROM don_hang_lab.orders_mut;   -- only 2026-01 rows

SELECT name, reason FROM system.detached_parts
WHERE database='don_hang_lab' AND table='orders_mut';

-- 3. Bring it back
ALTER TABLE don_hang_lab.orders_mut ATTACH PARTITION '202602';

SELECT count() AS rows_after_attach FROM don_hang_lab.orders_mut;

-- 4. Drop it for good (instant, no mutation)
ALTER TABLE don_hang_lab.orders_mut DROP PARTITION '202602';
```

## 5. Expected output

```text
Step 1: rows 2 -> (OPTIMIZE FINAL) -> rows 1
Step 2: rows = 2000
Step 3: Ca phe unit_price doubled (35000 -> 70000)
Step 4: mutation is_done = 1, parts_to_do = 0, latest_fail_reason = ''
Step 5: rows < 2000
Part C: Da Nang absent from GROUP BY city
Part D: rows_after_detach = 202601 rows only; rows_after_attach restored; DROP removes them
```

## 6. Verification

```sql
-- 1. TTL removed exactly the expired row
SELECT count() FROM don_hang_lab.orders_stale;             -- 1

-- 2. No mutation is still running
SELECT count() FROM system.mutations
WHERE database='don_hang_lab' AND table='orders_mut' AND is_done = 0;   -- 0

-- 3. Detached part is gone after DROP
SELECT count() FROM system.detached_parts
WHERE database='don_hang_lab' AND table='orders_mut';      -- 0
```

## 7. Cleanup

```sql
DROP TABLE IF EXISTS don_hang_lab.orders_stale;
DROP TABLE IF EXISTS don_hang_lab.orders_ttl_keep;
DROP TABLE IF EXISTS don_hang_lab.orders_mut;
```

## 8. Challenge exercises

1. Add a **two-stage TTL**: delete after 2 years, but move to a cold volume with `TO VOLUME` first.
2. Kill a long-running mutation with `KILL MUTATION WHERE database='don_hang_lab' AND table='orders_mut'`
   and explain why the parts it already rewrote stay rewritten.
3. `DETACH TABLE don_hang_lab.orders_mut`, then `ATTACH TABLE …`, and explain the difference from
   `DETACH/ATTACH PARTITION`.
4. Show that `DELETE FROM` and `ALTER … DELETE` produce different `system.parts` footprints.

## 9. Solutions

```sql
-- 1. Tiered TTL
ALTER TABLE don_hang_lab.orders_ttl_keep
    MODIFY TTL order_time + INTERVAL 6 MONTH TO VOLUME 'cold',
               order_time + INTERVAL 2 YEAR  DELETE;
```

```sql
-- 2. Cancel pending mutations
KILL MUTATION WHERE database='don_hang_lab' AND table='orders_mut' AND is_done = 0;
-- Parts already mutated keep the new values; the mutation is not transactional.
```

```text
3. DETACH TABLE removes the whole table from the server (metadata + data offline);
   DETACH PARTITION only takes one partition offline. ATTACH reverses each respectively.
4. DELETE FROM only adds a row-exists mask (small, fast); ALTER DELETE rewrites parts
   (large, slow) and is tracked in system.mutations.
```
