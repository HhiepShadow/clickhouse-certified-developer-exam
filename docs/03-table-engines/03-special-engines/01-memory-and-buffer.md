# Memory and Buffer

> Module: 03-table-engines | Difficulty: Intermediate | Exam weight: Medium

## 1. Concept

### Memory

The `Memory` engine stores data **only in RAM**, uncompressed, in a **single part**. It is used for
small tables you read whole (dictionaries-ish lookups, temporary join targets).

- **Non-persistent**: the data is lost on server restart (only the table definition survives).
- **Single part / single thread**: reads are not parallel; there is no index beyond the primary key
  if you declare one.
- `SETTINGS` control a size cap; when exceeded, **new inserts are refused** (they don't evict old
  data): `min_bytes_to_keep`, `max_bytes_to_keep`, `min_rows_to_keep`, `max_rows_to_keep`.
- Lookup performance is roughly O(1) hashing for a single equality key, so it's good as a JOIN
  right-hand side pulled into memory.

### Buffer

The `Buffer` engine sits **in front of a target table** and accumulates inserts **in memory**,
flushing them to the destination when thresholds are reached.

- It **stores nothing permanently** — it's a write buffer; data lives in RAM until flushed.
- Flush triggers: elapsed time, row count, or byte size (any of the three).
- Reads against a `Buffer` table see **buffered + destination** rows.
- Loses buffered data on unclean shutdown/restart.

Signature:

```sql
ENGINE = Buffer(database, table, num_layers,
                min_time, max_time,
                min_rows, max_rows,
                min_bytes, max_bytes)
```

## 2. Syntax & Key APIs

```sql
-- Memory: cap the in-RAM size
CREATE TABLE lookup
( key UInt64, value String )
ENGINE = Memory
SETTINGS max_rows_to_keep = 1000000, max_bytes_to_keep = 100000000;

-- Buffer: 16 layers, flush every 10..60 s, or at 10k..1M rows, or 10MB..100MB
CREATE TABLE orders_buffer AS orders
ENGINE = Buffer(currentDatabase(), orders, 16,
                10, 60, 10000, 1000000, 10000000, 100000000);
```

- Enabling `Buffer` is usually done by writing to the buffer table; a background thread flushes.
- To force a flush: `OPTIMIZE TABLE orders_buffer` or drop the buffer table (flushes remaining).
- `Buffer` can be defined with or without a `AS target_table` schema.

## 3. Worked Examples

### 3.1 Memory lookup table

```sql
CREATE TABLE city_tz (city LowCardinality(String), tz String)
ENGINE = Memory;

INSERT INTO city_tz VALUES
  ('Ha Noi','Asia/Bangkok'), ('Da Nang','Asia/Bangkok'), ('TP HCM','Asia/Bangkok');

SELECT price.city, price.product, tz.tz
FROM orders price
LEFT JOIN city_tz AS tz ON price.city = tz.city
LIMIT 3;
```

### 3.2 Buffer in front of an orders table

```sql
-- Target: a normal MergeTree table
CREATE TABLE orders
(order_id UInt32, order_time DateTime, city LowCardinality(String),
 product LowCardinality(String), quantity UInt8, unit_price UInt32)
ENGINE = MergeTree ORDER BY (city, order_time);

-- Buffer target
CREATE TABLE orders_buffer AS orders
ENGINE = Buffer(currentDatabase(), orders, 16, 10, 60,
                1000, 100000, 1000000, 10000000);

-- Many small inserts go to the buffer...
INSERT INTO orders_buffer
SELECT * FROM file('don_hang.csv','CSVWithNames',
 'order_id UInt32, order_time DateTime, city LowCardinality(String),
  product LowCardinality(String), quantity UInt8, unit_price UInt32');

-- Force a flush to `orders`
OPTIMIZE TABLE orders_buffer FINAL;

SELECT count() FROM orders;
```

## 4. Tips & Tricks

- Use `Memory` for **small, read-whole** tables (lookup/reference data). Never for growing fact
  tables.
- Use `Buffer` when an application **cannot batch** its inserts and you want to protect the target
  MergeTree from part explosion.
- Set buffer thresholds deliberately: `min_*` delays the flush, `max_*` forces it.
- For persistent lookup data, prefer a **dictionary** or a small `MergeTree` over `Memory`, since
  `Memory` is wiped on restart.
- A JOIN whose right side fits in RAM is often automatically "memory-like" without a Memory table.

## 5. Common Pitfalls (Exam Traps)

- **Memory is not durable.** Restart the server and every `Memory` table row is gone.
- **`Memory` refuses new inserts once the size cap is hit** — it does not evict. Your writers get
  errors.
- **`Buffer` is not a queue and not durable.** Un-flushed rows are lost on crash.
- **Buffer only helps writes.** It does not accelerate arbitrary reads of the destination.
- **`Distributed` vs `Buffer` confusion**: both "sit in front of" other tables, but `Distributed`
  distributes across shards and is part of the cluster topology; `Buffer` only batches in RAM.
- **Multiple buffer layers** (`num_layers > 1`) reduce lock contention but increase memory.

## 6. Hands-on Lab

1. Create `city_tz` (`Memory`) and JOIN it against `orders`.
2. Inspect `system.parts` for the Memory table — it holds a **single part**.
3. Create `orders_buffer` in front of `orders` and insert `don_hang.csv` into the buffer.
4. Flush with `OPTIMIZE TABLE orders_buffer FINAL` and confirm `orders` now has the rows.
5. Explain what would happen to both tables on a server restart (data lost in Memory + Buffer;
   only `orders` persists).

```python
import clickhouse_connect, os
from dotenv import load_dotenv
load_dotenv()
c = clickhouse_connect.get_client(host=os.getenv("HOST"),
    user=os.getenv("USER_NAME"), password=os.getenv("PASSWORD"), secure=True)

c.command("CREATE TABLE IF NOT EXISTS city_tz (city LowCardinality(String), tz String) ENGINE=Memory")
c.command("INSERT INTO city_tz VALUES ('Ha Noi','Asia/Bangkok'),('Da Nang','Asia/Bangkok')")
print(c.query("SELECT count() FROM city_tz").result_set)

c.command("""CREATE TABLE IF NOT EXISTS orders
(order_id UInt32, order_time DateTime, city LowCardinality(String),
 product LowCardinality(String), quantity UInt8, unit_price UInt32)
ENGINE = MergeTree ORDER BY (city, order_time)""")
c.command("CREATE TABLE IF NOT EXISTS orders_buffer AS orders "
          "ENGINE = Buffer(currentDatabase(), orders, 16, 10, 60, 1000, 100000, 1000000, 10000000)")
c.command("OPTIMIZE TABLE orders_buffer FINAL")   # flush
print(c.query("SELECT count() FROM orders").result_set)
```

## 7. Practice Exam Questions (with answers)

> **Original, exam-style questions** — not leaked or official content.

**Q1.** Where does a `Memory` table store its data, and what happens on restart?
**A.** Entirely in RAM; all rows are lost on restart (only the definition persists).

**Q2.** What happens when a `Memory` table exceeds `max_bytes_to_keep`?
**A.** New inserts are rejected (old data is not evicted).

**Q3.** What does a `Buffer` flush to, and what triggers a flush?
**A.** It flushes to its configured target table (database + table), when any of the time/row/byte
thresholds is reached (or on `OPTIMIZE`/drop).

**Q4.** Is `Buffer` durable?
**A.** No — rows held in the buffer are lost on an unclean restart.

**Q5.** A read `SELECT ... FROM buffer_table` — what does it return?
**A.** The union of buffered (not-yet-flushed) rows and the destination table's rows.

**Q6.** Which engine best fits a small reference table joined into large queries?
**A.** `Memory` (or a dictionary / small `MergeTree` if persistence is required).

**Q7.** How many parts does a `Memory` table have after several inserts?
**A.** Exactly one — `Memory` keeps a single part.

## 8. References

- ClickHouse docs — Memory engine: <https://clickhouse.com/docs/en/engines/table-engines/special/memory>
- ClickHouse docs — Buffer engine: <https://clickhouse.com/docs/en/engines/table-engines/special/buffer>
- Next: [02-distributed](02-distributed.md)
