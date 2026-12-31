# 01 — INSERT Statements

> Module: 06-data-ingestion | Difficulty: Intermediate | Study priority: High

## 1. Concept

Batch inserts to limit new MergeTree parts. A flush can create several parts across partitions, and multiple asynchronous inserts can share a flush.

There are four practical insert forms:

1. `INSERT INTO t VALUES (...)` — literal rows (small volumes, tests, demos).
2. `INSERT INTO t SELECT ...` — copy / transform from another table or a table function.
3. `INSERT INTO t FORMAT <fmt>` — bulk parse of a stream in a specified input format.
4. `INSERT INTO t SELECT ... FROM input(...) FORMAT ...` — bind a format to the server and read via a helper.

The rules that make inserts safe and fast at scale are the **async insert** settings and the
**deduplication** settings, plus a precise understanding of how ClickHouse treats special column
kinds (`DEFAULT`, `EPHEMERAL`, `ALIAS`, `MATERIALIZED`) during writes.

## 2. Syntax & Key APIs

```sql
-- 1. Literal values
INSERT INTO don_hang (order_id, order_time, city, product, quantity, unit_price)
VALUES (1001, '2026-01-01 08:00:00', 'Ha Noi', 'Banh mi', 2, 25000),
       (1002, '2026-01-01 08:05:00', 'Da Nang', 'Ca phe', 1, 35000);

-- 2. INSERT ... SELECT (copy / transform)
INSERT INTO don_hang_archive
SELECT * FROM don_hang WHERE order_time < '2026-01-01';

-- 3. INSERT ... FORMAT (bulk text stream)
INSERT INTO don_hang FORMAT CSVWithNames
"order_id","order_time","city","product","quantity","unit_price"
2001,"2026-02-01 10:00:00","TP HCM","Tra sua",3,45000

```

Run the fourth example separately with its own CSV payload.

```sql
INSERT INTO don_hang
SELECT order_id, order_time, city, lower(product), quantity, unit_price
FROM input('order_id UInt32, order_time DateTime, city String, product String, quantity UInt8, unit_price UInt32')
FORMAT CSVWithNames
order_id,order_time,city,product,quantity,unit_price
2002,"2026-02-01 10:00:00","Ha Noi","Tra sua",1,45000
```

Async insert settings (best for many small / streaming inserts):

```sql
INSERT INTO don_hang
SETTINGS async_insert = 1, wait_for_async_insert = 1
VALUES (3001, '2026-03-01 12:00:00', 'Ha Noi', 'Banh mi', 1, 25000);
```

Deduplication settings (protect against retries on replicated/Cloud tables):

```sql
INSERT INTO don_hang SETTINGS insert_deduplicate = 1
VALUES (3002, '2026-03-01 12:01:00', 'Da Nang', 'Ca phe', 2, 35000);
```

## 3. Worked Examples

Assign defaults when a column is omitted:

```sql
CREATE TABLE orders_default (
    id         UInt32,
    city       LowCardinality(String) DEFAULT 'unknown',
    created_at DateTime DEFAULT now()
) ENGINE = MergeTree ORDER BY id;

INSERT INTO orders_default (id) VALUES (1);   -- city='unknown', created_at=now()
```

`ALIAS` and `MATERIALIZED` columns are **not** insertable:

```sql
CREATE TABLE orders_special (
    qty        UInt8,
    price      UInt32,
    total      UInt32 ALIAS qty * price,               -- computed on read, NOT stored
    total_mat  UInt32 MATERIALIZED qty * price,          -- computed on insert, stored
    note       String EPHEMERAL                          -- not stored, usable in DEFAULT
) ENGINE = MergeTree ORDER BY qty;

INSERT INTO orders_special (qty, price) VALUES (3, 1000);
-- total     -> 3000 (read time), total_mat -> 3000 (stored)
```

Copy rows across tables with transformation:

```sql
INSERT INTO don_hang (order_id, order_time, city, product, quantity, unit_price)
SELECT number + 100000, now(), 'Ha Noi', 'Banh mi', 1, 25000
FROM numbers(1000);
```

## 4. Tips & Tricks

- **Batch.** Aim for ~100k–1M rows per insert (or 10 MB–1 GB per statement). Fewer, larger inserts =
  fewer parts = healthier merges.
- Use `async_insert = 1` with `wait_for_async_insert = 1` for streaming clients that emit many tiny
  inserts; the server buffers them and flushes a single larger part.
- `wait_for_async_insert = 0` (fire-and-forget) maximizes throughput but the client does not learn
  about insert errors — use only when you can tolerate that.
- `insert_deduplicate = 1` (default on replicated tables) makes a retried identical insert a no-op.
  Use `insert_deduplication_token` to make logically different inserts share a dedup identity.
- Insert in **primary-key order** when possible; it reduces parts fragmentation and improves query
  performance.
- Prefer `INSERT ... SELECT` for internal movement instead of round-tripping data to the client.

## 5. Common Pitfalls (Exam Traps)

- **Trap: "async_insert replaces batching."** It reduces part proliferation, but the best practice is
  still to batch on the client. Async inserts add write latency and memory pressure.
- **Trap: `wait_for_async_insert = 0` hides errors.** With it disabled you cannot rely on the INSERT
  response to confirm success.
- **Trap: `MATERIALIZED` vs `ALIAS`.** `ALIAS` is *not stored* and *not insertable*; `MATERIALIZED` is
  *stored*, *not insertable* (the server computes it), and *included in `SELECT *`* (unlike `ALIAS`,
  which is included in `SELECT *` too — but never persisted).
- **Trap: `EPHEMERAL` columns cannot be selected.** They exist only to feed `DEFAULT` expressions of
  other columns.
- **Trap: INSERT is not transactional across multiple statements.** ClickHouse does not roll back a
  partially inserted batch the way OLTP engines do.
- **Trap: dedup blocks are per-table and per-partition batch.** Dedup does not merge two *different*
  inserts even if their rows overlap.

## 6. Hands-on Lab

Create the `don_hang` table and exercise every insert form, then verify.

```sql
CREATE TABLE don_hang (
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
) ENGINE = MergeTree
ORDER BY (city, order_time);

-- (1) VALUES
INSERT INTO don_hang VALUES
    (1, '2026-01-01 08:00:00', 'Ha Noi', 'Banh mi', 4, 25000),
    (2, '2026-01-01 08:30:00', 'Da Nang', 'Ca phe', 2, 35000);

-- (2) SELECT from a table function
INSERT INTO don_hang
SELECT number + 1000, now(), 'TP HCM', 'Tra sua', 1, 45000 FROM numbers(500);

-- (3) FORMAT
INSERT INTO don_hang FORMAT CSVWithNames
3,"2026-01-01 09:00:00","TP HCM","Tra sua",5,45000

-- Verify
SELECT count() FROM don_hang;
SELECT city, count() FROM don_hang GROUP BY city ORDER BY city;
```

Inspect how many parts those inserts created:

```sql
SELECT partition, count() AS parts, sum(rows) AS rows
FROM system.parts
WHERE table = 'don_hang' AND active
GROUP BY partition ORDER BY partition;
```

## 7. Practice Exam Questions (with answers)

> These are **exam-style practice questions**, not leaked or official exam content.

**Q1.** Which column type is *not* included in an `INSERT INTO t VALUES (...)` list?
A) `DEFAULT`  B) `MATERIALIZED`  C) `Nullable`  D) `LowCardinality`
**Answer: B.** `MATERIALIZED` (and `ALIAS`, `EPHEMERAL`) columns are computed by the server and cannot
be inserted into.

**Q2.** You ingest a stream of single-row inserts and see hundreds of tiny parts. Which setting most
directly fixes this?
A) `insert_deduplicate`  B) `async_insert`  C) `max_threads`  D) `optimize_on_insert`
**Answer: B.** `async_insert` batches small inserts server-side before flushing.

**Q3.** What does `wait_for_async_insert = 0` change?
A) Disables dedup  B) Returns immediately without waiting for the buffer flush, hiding errors
C) Forces synchronous insert  D) Enables Kafka
**Answer: B.** The call returns as soon as the data is buffered, and the client cannot see insert
failures.

**Q4.** Which statement about an `ALIAS` column is correct?
A) Stored on disk  B) Insertable  C) Computed on read, not stored  D) Must be `Nullable`
**Answer: C.** `ALIAS` computes a value at query time and is never persisted.

**Q5.** You retry a network-failed `INSERT` and worry about duplicate rows. Which feature helps on a
replicated table?
A) `insert_deduplicate`  B) `FINAL`  C) `OPTIMIZE TABLE`  D) TTL
**Answer: A.** `insert_deduplicate` (default on replicated tables) recognizes the retried identical
batch and skips it.

**Q6.** Write the shortest statement that inserts 1,000 rows into `don_hang` without listing literals.
**Answer:**
```sql
INSERT INTO don_hang
SELECT number+100000, now(), 'Ha Noi', 'Banh mi', 1, 25000 FROM numbers(1000);
```

**Q7.** An `EPHEMERAL` column can be…?
A) Selected in the final result  B) Used in a `DEFAULT` expression of another column
C) Inserted into directly  D) Indexed
**Answer: B.** `EPHEMERAL` columns exist only to feed `DEFAULT` expressions; they are not stored or
selectable.

## 8. References

- Official docs: *INSERT INTO* — `https://clickhouse.com/docs/en/sql-reference/statements/insert-into`
- Official docs: *Async Inserts* — `https://clickhouse.com/docs/en/optimize/asynchronous-inserts`
- Official docs: *DEFAULT / MATERIALIZED / ALIAS* — `https://clickhouse.com/docs/en/sql-reference/statements/create/table`
- Related topics: [02-input-formats.md](02-input-formats.md), [03-bulk-loading-files.md](03-bulk-loading-files.md)
