# 04 — Streaming & Kafka

> Module: 06-data-ingestion | Difficulty: Advanced | Study priority: Medium

## 1. Concept

Continuous ingestion is handled by the **Kafka table engine** together with a **materialized view**.
The pattern is fixed and appears frequently on the exam:

> A **Kafka engine table** acts as a *consumer* (it is not a real stored table — it reads from a
> broker). A **materialized view** on top of it selects rows and inserts them into a target MergeTree
> table. The Kafka table has *no storage*; the MergeTree table is where data actually lives.

```
Kafka topic ──▶ [kafka_events engine table] ──▶ [MV: SELECT ... INSERT] ──▶ [MergeTree target]
                        (consumer, no storage)                                 (stored data)
```

Delivery semantics:

- **At-least-once** is the default: if the insert into the target fails *after* the offset was
  committed, a message can be delivered again. Use **`insert_deduplicate`** +
  **`insert_deduplication_token`** with a deterministic key to make it effectively **exactly-once**
  for a MergeTree target.
- Reading position is controlled by `kafka_skip_broken_messages`, `kafka_auto_offset_reset`, etc.

## 2. Syntax & Key APIs

Kafka engine table (consumer; no storage):

```sql
CREATE TABLE kafka_events (
    order_id   UInt32,
    order_time DateTime,
    city       String,
    product    String,
    quantity   UInt8,
    unit_price UInt32
) ENGINE = Kafka
SETTINGS
    kafka_broker_list      = '<broker>:9092',
    kafka_topic_list       = 'orders',
    kafka_group_name       = 'ch_orders_consumer',
    kafka_format           = 'JSONEachRow',
    kafka_num_consumers    = 2,
    kafka_skip_broken_messages = 100;
```

Target MergeTree table and the materialized view that wires them:

```sql
CREATE TABLE don_hang_stream (
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
) ENGINE = MergeTree ORDER BY (city, order_time);

CREATE MATERIALIZED VIEW mv_orders TO don_hang_stream AS
SELECT order_id, order_time, city, product, quantity, unit_price
FROM kafka_events;
```

Common `kafka_*` settings:

| Setting | Purpose |
| --- | --- |
| `kafka_broker_list` | Comma-separated brokers |
| `kafka_topic_list` | Subscribed topic(s) |
| `kafka_group_name` | Consumer group (shares offsets) |
| `kafka_format` | Input format (`JSONEachRow`, `CSV`, ...) |
| `kafka_num_consumers` | Parallel consumers (≤ partitions) |
| `kafka_skip_broken_messages` | Tolerance for malformed rows |
| `kafka_auto_offset_reset` | `earliest` / `latest` on missing offset |

## 3. Worked Examples

Load a Kafka **table function** ad hoc (no engine table, quick read):

```sql
SELECT *
FROM kafka('orders_topic', '<broker>:9092', 'adhoc_group', 'JSONEachRow')
LIMIT 10;
```

HTTP interface as a streaming sink — POST rows continuously:

```bash
# Each POST appends a batch; keep the connection short and frequent (with async_insert).
curl --user '<user>:<password>' \
  --data-binary '{"order_id":1,"order_time":"2026-01-01 08:00:00","city":"Ha Noi","product":"Banh mi","quantity":4,"unit_price":25000}' \
  'https://<host>:8443/?query=INSERT%20INTO%20don_hang%20FORMAT%20JSONEachRow&async_insert=1&wait_for_async_insert=1'
```

Topic-to-table naming trick — materialize through a buffer target:

```sql
-- Optional double-buffer: Kafka -> Buffer -> MergeTree, for burst smoothing
CREATE TABLE don_hang_buffer AS don_hang_stream ENGINE = Buffer(<db>, don_hang_stream, 16, 10, 100, 10000, 1000000, 10000000, 100000000);

CREATE MATERIALIZED VIEW mv_orders TO don_hang_buffer AS
SELECT * FROM kafka_events;
```

## 4. Tips & Tricks

- `kafka_num_consumers` should not exceed the topic's partition count; extra consumers idle.
- Keep the Kafka engine table **schema** aligned with the target MergeTree (types and order).
- Use a **stable `kafka_group_name`** so restarts resume from the committed offset.
- For exactly-once into a replicated target, rely on automatic `insert_deduplicate` (default 1) — the
  MV re-insert of the same block is deduplicated.
- For single-node/self-managed, **clickhouse-pulse** is a convenience tool that scans live Kafka
  partitions and loads data with the Kafka engine pattern into a target table.
- Prefer the Kafka engine over polling from the client for high throughput; prefer HTTP +
  `async_insert` for lower-volume app telemetry.

## 5. Common Pitfalls (Exam Traps)

- **Trap: "the Kafka engine table stores data."** It stores **nothing**. Data lives in the MV target.
  Querying the Kafka table re-consumes from the broker.
- **Trap: a materialized view without a target.** `CREATE MATERIALIZED VIEW ... TO db.table` is
  required; without `TO`, the MV would need its own inner storage and behaves differently.
- **Trap: at-least-once ≠ exactly-once.** Default Kafka ingestion can duplicate rows on failure; you
  must configure dedup to get exactly-once *effects* in the target.
- **Trap: consumer group mismatch.** Changing `kafka_group_name` resets offsets and can reprocess the
  whole topic (duplicating data or missing the intended start point).
- **Trap: `kafka_num_consumers` > partitions.** Extra consumers do nothing.
- **Trap: thinking MV transformation is editable in place.** The MV's `SELECT` is fixed at creation;
  to change it, drop and recreate the MV.

## 6. Hands-on Lab

You can run the DDL without a broker; the Kafka table simply will not receive data until a broker
exists. Verify the pipeline shape with the repo dataset.

```sql
-- 1. Target table
CREATE TABLE don_hang_stream (
    order_id   UInt32, order_time DateTime,
    city LowCardinality(String), product LowCardinality(String),
    quantity UInt8, unit_price UInt32
) ENGINE = MergeTree ORDER BY (city, order_time);

-- 2. Kafka consumer table (substitute a real broker + topic)
CREATE TABLE kafka_events (
    order_id UInt32, order_time DateTime,
    city String, product String, quantity UInt8, unit_price UInt32
) ENGINE = Kafka
SETTINGS kafka_broker_list='<broker>:9092', kafka_topic_list='orders',
         kafka_group_name='ch_orders_consumer', kafka_format='JSONEachRow',
         kafka_num_consumers=1;

-- 3. Materialized view wiring consumer -> target
CREATE MATERIALIZED VIEW mv_orders TO don_hang_stream AS
SELECT order_id, order_time, city, product, quantity, unit_price FROM kafka_events;

-- 4. Simulate the "target" side by inserting app events over HTTP
--    (so you can see don_hang_stream fill up even without Kafka)
INSERT INTO don_hang_stream FORMAT JSONEachRow
{"order_id":1,"order_time":"2026-01-01 08:00:00","city":"Ha Noi","product":"Banh mi","quantity":4,"unit_price":25000}

SELECT count() FROM don_hang_stream;

-- 5. Inspect consumer state (requires broker)
SELECT * FROM system.kafka_consumers;
```

## 7. Practice Exam Questions (with answers)

> **Exam-style practice questions — not leaked or official exam content.**

**Q1.** In the Kafka → MergeTree pattern, where is data actually stored?
A) In the Kafka engine table  B) In the materialized view  C) In the target MergeTree table
D) In ZooKeeper
**Answer: C.** The Kafka table is a stateless consumer; the MergeTree target holds the data.

**Q2.** What is the default delivery semantics of Kafka ingestion into ClickHouse?
A) Exactly-once  B) At-most-once  C) At-least-once  D) Exactly-twice
**Answer: C.** At-least-once; duplicates are possible on failure.

**Q3.** Which setting can make Kafka ingestion effectively exactly-once into a MergeTree target?
A) `insert_deduplicate = 1` (with a deterministic dedup token)  B) `max_threads`  C) TTL  D) `FINAL`
**Answer: A.** Deduplication collapses re-inserted identical blocks.

**Q4.** What happens if `kafka_num_consumers` exceeds the topic partition count?
A) Error  B) Data loss  C) Extra consumers idle  D) Duplicates
**Answer: C.** Consumers beyond the partition count cannot be assigned a partition.

**Q5.** To quickly read messages from a topic **without** creating an engine table, you use…
A) `system.kafka`  B) the `kafka()` table function  C) `input()`  D) `file()`
**Answer: B.** The `kafka(...)` table function reads a topic ad hoc.

**Q6.** What is `clickhouse-pulse`?
A) A query cache  B) A tool that scans live Kafka partitions and loads them using the Kafka engine
pattern  C) A monitoring dashboard  D) A backup format
**Answer: B.** It automates the Kafka-engine → target ingestion pattern.

**Q7.** Why keep a stable `kafka_group_name`?
A) Improves compression  B) Preserves committed offsets across restarts  C) Enables dedup  D) Speeds merges
**Answer: B.** The consumer group name identifies the stored offset; changing it resets consumption.

## 8. References

- Official docs: *Kafka table engine* — `https://clickhouse.com/docs/en/engines/table-engines/integrations/kafka`
- Official docs: *Data flow with Kafka* — `https://clickhouse.com/docs/en/integrations/kafka`
- Official docs: *HTTP interface* — `https://clickhouse.com/docs/en/interfaces/http`
- Related topics: [01-insert-statements.md](01-insert-statements.md), [03-bulk-loading-files.md](03-bulk-loading-files.md)
