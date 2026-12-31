# File and Null

> For `ccd_lab.orders`, first load the CSV with [Cloud lab 01](../../cloud/README.md). For self-managed engines, run the load against the local server instead. Check [Cloud compatibility](https://clickhouse.com/docs/cloud/reference/cloud-compatibility) before choosing an engine.

> Module: 03-table-engines | Difficulty: Intermediate | Study priority: Medium

## 1. Concept

### File

The `File` engine turns a **file on disk in a specific ClickHouse input format** into a table. It is
useful for ad-hoc analysis of exported data and for staging.

- You specify the **format** (e.g. `CSV`, `TSV`, `JSONEachRow`, `Parquet`) and the **path**.
- Writes append to the file in that format; reads parse it.
- Not a high-performance analytical store — use it for **convenience**, not for facts.

### Null

The `Null` engine stores **nothing** — every `INSERT` is discarded and every `SELECT` returns an
empty result. It looks useless but is genuinely handy:

- As a **sink** so that a `MATERIALIZED VIEW` attached to it still fires and writes into a real
  target table. This is the classic "MV on a Null table" pattern for building pipelines whose
  source is fed by the application.

```sql
CREATE TABLE raw_stream (...) ENGINE = Null;
CREATE MATERIALIZED VIEW mv TO agg AS SELECT ... FROM raw_stream ...;
-- INSERT INTO raw_stream ...  → discarded, but mv writes into `agg`
```

- As a placeholder schema when only side effects (e.g. a distribution) matter.

## 2. Syntax & Key APIs

```sql
-- File: (format, path)  — path under user_files if relative
CREATE TABLE t (col1 UInt32, col2 String) ENGINE = File(CSV, 'data/export.csv');

-- Null: schema only
CREATE TABLE t (col1 UInt32, col2 String) ENGINE = Null;
```

Notes:

- `File(Format, Path)`. Relative paths resolve under `user_files`. You may supply a compression
  suffix (e.g. `data.csv.gz`).
- `Null` accepts any schema; there are no keys or settings.

## 3. Worked Examples

### 3.1 Read a CSV file as a table

```sql
CREATE TABLE don_hang_file
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = File(CSVWithNames, 'don_hang.csv');

SELECT city, sum(quantity * unit_price) AS revenue
FROM don_hang_file
GROUP BY city
ORDER BY revenue DESC;
```

> For ClickHouse Cloud, upload local files via the native client or use a supported remote source such as S3.

### 3.2 Null as an MV source

```sql
CREATE TABLE raw_orders
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = Null;

CREATE TABLE city_totals
(
    city    LowCardinality(String),
    orders  UInt64,
    revenue UInt64
)
ENGINE = SummingMergeTree((orders, revenue))
ORDER BY city;

CREATE MATERIALIZED VIEW city_totals_mv TO city_totals AS
SELECT
    city,
    count()                            AS orders,
    sum(toUInt64(quantity)*unit_price) AS revenue
FROM raw_orders
GROUP BY city;

-- The INSERT is discarded from `raw_orders`, but the MV populates `city_totals`.
INSERT INTO raw_orders
SELECT * FROM ccd_lab.orders;

SELECT * FROM city_totals ORDER BY revenue DESC;
SELECT count() FROM raw_orders;   -- 0 — Null stores nothing
```

## 4. Tips & Tricks

- Use `File` for one-off exploration of exported files; use a MergeTree for anything you query
  repeatedly.
- The **Null + MV** pattern decouples "what the writer sends" from "what gets stored": the writer
  inserts into `raw_orders` with a stable schema, while the MV materializes tailored tables.
- Combine Null with a `Kafka`/`Buffer` source when the app should not own a real table.
- For remote files, prefer table functions (`file`, `url`, `s3`, `hdfs`) over the `File` engine.

## 5. Common Pitfalls (Exam Traps)

- **`Null` stores nothing but is not a no-op** — attached materialized views **do** fire. This is the
  whole point and a favourite exam twist.
- **`SELECT` from a `Null` table always returns empty**, even right after an insert.
- **`File` is not durable indexing** — it re-parses on read; no sort order, no index.
- **Path scope.** Relative `File` paths resolve under `user_files`; Cloud restricts local disk.
- **Format mismatch** between the file and the declared format/path produces parse errors, not
  silent coercion.
- Don't confuse `Null` (a table engine) with the SQL `NULL` value or `Nullable` type.

## 6. Hands-on Lab

1. Create `don_hang_file` (`ENGINE = File`) pointing at `don_hang.csv` (self-managed only) and run a
   revenue aggregation.
2. Create `raw_orders` (`Null`) + `city_totals` (`SummingMergeTree`) + the MV.
3. Insert `don_hang.csv` into `raw_orders`; show `SELECT count()` on `raw_orders` is 0 but
   `city_totals` is populated.
4. Explain why this pattern is used in production pipelines.

```python
import clickhouse_connect, os
from dotenv import load_dotenv
load_dotenv()
c = clickhouse_connect.get_client(host=os.getenv("HOST"),
    user=os.getenv("USER_NAME"), password=os.getenv("PASSWORD"), secure=True)

c.command("CREATE TABLE IF NOT EXISTS raw_orders (order_id UInt32, order_time DateTime, "
          "city LowCardinality(String), product LowCardinality(String), "
          "quantity UInt8, unit_price UInt32) ENGINE = Null")
# ... create city_totals + MV, insert, then:
print("raw:", c.query("SELECT count() FROM raw_orders").result_set[0][0])   # 0
print("tot:", c.query("SELECT count() FROM city_totals").result_set[0][0])  # > 0
```

## 7. Practice Exam Questions (with answers)

> **Original, exam-style questions** — not leaked or official content.

**Q1.** What does `ENGINE = Null` store?
**A.** Nothing — inserts are discarded and selects return empty.

**Q2.** Why attach a materialized view to a `Null` table?
**A.** The MV still fires on insert, so you can route incoming data into real target tables while the
source table itself stores nothing.

**Q3.** What are the two arguments of the `File` engine?
**A.** The data **format** and the **path**.

**Q4.** After `INSERT INTO null_table SELECT ...`, what does `SELECT count() FROM null_table`
return?
**A.** `0`.

**Q5.** Is a `File` table a good store for a fact table you query repeatedly?
**A.** No — it re-parses a file on read with no index/sort; use a MergeTree.

**Q6.** Which table function reads a remote HTTP file, as an alternative to the `File` engine?
**A.** The `url()` (and `s3()`) table function.

**Q7.** A developer inserts into a `Null` table and expects nothing to happen anywhere. What is
wrong?
**A.** Any materialized view attached to the Null table still executes and writes to its target.

## 8. References

- ClickHouse docs — File engine: <https://clickhouse.com/docs/en/engines/table-engines/special/file>
- ClickHouse docs — Null engine: <https://clickhouse.com/docs/en/engines/table-engines/special/null>
- ClickHouse docs — table functions (`file`, `url`, `s3`): <https://clickhouse.com/docs/en/sql-reference/table-functions>
- Next: [05-integration-engines](05-integration-engines.md)
