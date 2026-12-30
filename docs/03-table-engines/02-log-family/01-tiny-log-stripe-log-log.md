# TinyLog, StripeLog and Log

> Module: 03-table-engines | Difficulty: Beginner | Exam weight: Medium

## 1. Concept

The three **Log** engines are the simplest storage engines in ClickHouse. Their defining properties:

- **No merging.** Every `INSERT` appends a new block (a "part"); parts are never combined.
- **No persistent / sparse index.** There is no primary key to prune data — a scan reads the block.
- **Whole-table orientation.** They are designed for small tables that are read completely.

They differ in **how a single part is written on disk**:

| Engine | Disk layout | Concurrent reads | Best for |
| --- | --- | --- | --- |
| `TinyLog` | One compressed file **per column** per part | No (single-threaded reads) | Very small tables, rarely read |
| `StripeLog` | All columns in **one file** per part, written in *stripes* | Yes | Writing many columns at once, large blocks |
| `Log` | One file per column, but with **marks** (`__marks.mrk`) | Yes | Small tables with many small inserts read concurrently |

Actively **do not use** these for: large datasets, point lookups by key, aggregation workloads, or
frequently updated tables. For almost all of those, use a MergeTree engine.

## 2. Syntax & Key APIs

```sql
CREATE TABLE t (cols...) ENGINE = TinyLog;
CREATE TABLE t (cols...) ENGINE = StripeLog;
CREATE TABLE t (cols...) ENGINE = Log;
```

No `ORDER BY`, `PARTITION BY`, `PRIMARY KEY`, or `SETTINGS` (MergeTree-specific) apply. They accept
a very small set of settings (e.g. compression).

Useful to confirm the "no merge, no index" behaviour:

```sql
SELECT engine, name, rows, bytes_on_disk FROM system.parts
WHERE database = currentDatabase() AND table = 't';
```

## 3. Worked Examples

### 3.1 A small lookup table

```sql
CREATE TABLE city_codes
(
    city  LowCardinality(String),
    code  String,
    tz    String
)
ENGINE = TinyLog;

INSERT INTO city_codes VALUES
    ('Ha Noi', 'HAN', 'Asia/Bangkok'),
    ('Da Nang', 'DAD', 'Asia/Bangkok'),
    ('TP HCM',  'SGN', 'Asia/Bangkok');

SELECT * FROM city_codes;
```

### 3.2 Staging table for a file import

```sql
CREATE TABLE staging_orders
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = Log;

INSERT INTO staging_orders
SELECT * FROM file('don_hang.csv', 'CSVWithNames',
 'order_id UInt32, order_time DateTime, city LowCardinality(String),
  product LowCardinality(String), quantity UInt8, unit_price UInt32');

-- Transform into a real MergeTree table
SELECT city, sum(quantity) FROM staging_orders GROUP BY city;
```

### 3.3 Steady small inserts with concurrent reads → `Log`

```sql
CREATE TABLE app_events (ts DateTime, msg String) ENGINE = Log;
INSERT INTO app_events VALUES (now(), 'started');
INSERT INTO app_events VALUES (now(), 'ready');
SELECT count() FROM app_events;
```

## 4. Tips & Tricks

- Reach for a Log engine only when the table is **small** and you **always read it whole**.
- `StripeLog` minimises the number of open files (one writer file per part) — good for wide tables.
- `Log` gives you concurrent reads plus marks, so it degrades more gracefully than `TinyLog` when
  many small inserts arrive.
- Prefer `TinyLog` for tiny static dictionaries that are read rarely.
- If you find yourself adding lots of rows, migrate to `MergeTree` — the schema is identical, so a
  `INSERT ... SELECT` from a Log staging table is trivial.

## 5. Common Pitfalls (Exam Traps)

- **"Log engines merge eventually."** False — they **never** merge. Rows stay in many parts forever.
- **"You can speed them up with ORDER BY / an index."** No index exists; there is nothing to prune.
- **Using them for large data.** Thousands of parts hurt read performance and metadata.
- **Expecting updates/dedup.** None of the Log engines deduplicate or collapse — they are append
  only.
- **Assuming all three support concurrent reads.** `TinyLog` does **not**; `StripeLog` and `Log` do.
- **Confusing `Log` with `LogManager`/server logs** — the engine is just named `Log`.

## 6. Hands-on Lab

Contrast Log engines with MergeTree on the `don_hang` data.

1. Create `staging_orders` (`Log`) and load `don_hang.csv`.
2. Create a `MergeTree` copy and load the same data.
3. Insert three extra rows into each and inspect `system.parts` — the Log table keeps growing its
   part count, the MergeTree table can merge.
4. Run `EXPLAIN indexes = 1` on a `WHERE city = '...'` query for both — the Log table has no index
   to prune.
5. `OPTIMIZE TABLE staging_orders FINAL` and show that nothing merges (still multiple parts).

```python
import clickhouse_connect, os
from dotenv import load_dotenv
load_dotenv()
c = clickhouse_connect.get_client(host=os.getenv("HOST"),
    user=os.getenv("USER_NAME"), password=os.getenv("PASSWORD"), secure=True)

c.command("CREATE TABLE IF NOT EXISTS staging_orders "
          "(order_id UInt32, order_time DateTime, city LowCardinality(String), "
          " product LowCardinality(String), quantity UInt8, unit_price UInt32) ENGINE = Log")

c.command("""INSERT INTO staging_orders
SELECT * FROM file('don_hang.csv','CSVWithNames',
 'order_id UInt32, order_time DateTime, city LowCardinality(String),
  product LowCardinality(String), quantity UInt8, unit_price UInt32')""")

c.command("INSERT INTO staging_orders VALUES (9999, now(), 'Ha Noi', 'Ca phe', 1, 35000)")
c.command("OPTIMIZE TABLE staging_orders FINAL")   # no-op: Log never merges
print(c.query("SELECT count() FROM system.parts WHERE active AND table='staging_orders'").result_set)
```

## 7. Practice Exam Questions (with answers)

> **Original, exam-style questions** — not leaked or official content.

**Q1.** Which property is TRUE of every Log-family engine?
**A.** They never merge parts and keep no persistent primary index.

**Q2.** Which Log engine does **not** support concurrent reads?
**A.** `TinyLog`.

**Q3.** `StripeLog` vs `Log`: what is the main layout difference?
**A.** `StripeLog` stores all columns together in striped files per part (fewer open files);
`Log` stores one file per column **with marks** and supports concurrent reads.

**Q4.** Pick the best engine for a 5-row, rarely-read static lookup table.
**A.** `TinyLog`.

**Q5.** A table will receive millions of rows and point lookups by key. Which engine?
**A.** A MergeTree engine (e.g. `MergeTree`/`ReplacingMergeTree`) — Log engines have no index and
cannot serve point lookups efficiently.

**Q6.** You run `OPTIMIZE TABLE log_table FINAL`. What happens?
**A.** Nothing meaningful — Log engines do not merge, so the number of parts is unchanged.

**Q7.** Which engine would you pick to stage a wide CSV import before transforming into a
`MergeTree` table?
**A.** `StripeLog` (or `Log`) — good for writing many columns in a block, then `INSERT ... SELECT`
into the real table.

## 8. References

- ClickHouse docs — Log family comparison:
  <https://clickhouse.com/docs/en/engines/table-engines/log-family>
- ClickHouse docs — TinyLog / StripeLog / Log:
  <https://clickhouse.com/docs/en/engines/table-engines/log-family/log>
- Next module: [03-special-engines](../03-special-engines/README.md)
