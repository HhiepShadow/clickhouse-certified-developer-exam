# What is ClickHouse?

> Module: 00-orientation | Difficulty: Beginner | Study priority: High

## 1. Concept

**ClickHouse** is an **open-source, column-oriented OLAP database management system**, written in
**C++**, designed for **real-time analytical queries over large volumes of data**. It was originally
built at Yandex in 2016 to power web analytics (a system that must answer aggregation queries over
billions of rows in sub-second time) and is now widely deployed for observability, product
analytics, time-series, and data warehousing.

Three words carry most of the definition and every exam question attaches to at least one of them:

- **Column-oriented** — values of the same column are stored contiguously on disk. A query touching
  3 of 100 columns reads only those 3 columns' data, not whole rows. This is the single biggest
  reason ClickHouse is fast at aggregations.
- **OLAP** — the target workload is *Online Analytical Processing*: scan-and-aggregate queries
  (`GROUP BY`, `count`, `sum`, `avg`) over huge datasets, returning relatively few rows. It is
  **not** *OLTP* (row-at-a-time transactions), covered in [03 — OLAP vs OLTP](03-olap-vs-oltp.md).
- **Vectorized** — instead of processing one value at a time, ClickHouse processes data in
  **blocks (columns of many values)** and uses CPU **SIMD** instructions, so one operation applies
  to a whole vector of values. This keeps the CPU pipeline busy and is why throughput is so high.

ClickHouse is a full **DBMS**, not just a query engine: it has its own SQL dialect (a superset of
standard SQL with analytic extensions), its own storage engines, ingestion, security, replication,
and a server. You interact with it over the **native protocol**, **HTTP/HTTPS**, or client libraries
such as `clickhouse_connect`.

## 2. Syntax & Key APIs

The fastest way to confirm you are talking to ClickHouse and to see its version and build:

```sql
SELECT version();          -- e.g. returns the server version string
SELECT 1;                  -- the canonical connectivity smoke test
```

Introspect the server identity and build details:

```sql
SELECT * FROM system.build_options;   -- compiler, flags, version, etc.
```

List databases and tables (as in the repo):

```sql
SHOW DATABASES;
SHOW TABLES FROM default;
```

Create a minimal MergeTree table — the canonical column-store DDL shape:

```sql
CREATE DATABASE IF NOT EXISTS lab;

CREATE TABLE IF NOT EXISTS lab.don_hang
(
    order_id    UInt32,
    order_time  DateTime,
    city        LowCardinality(String),
    product     LowCardinality(String),
    quantity    UInt8,
    unit_price  UInt32
)
ENGINE = MergeTree
ORDER BY (city, order_time);
```

## 3. Worked Examples

**Example 1 — Prove column orientation with a projection.**

```sql
-- Reads only the city column's data, not every column of every row.
SELECT city, count() AS orders
FROM lab.don_hang
GROUP BY city
ORDER BY orders DESC;
```

**Example 2 — Read the engine name of a table.**

```sql
SELECT name, engine
FROM system.tables
WHERE database = 'lab' AND name = 'don_hang';
```

**Example 3 — Show that storage is columnar by describing the schema.**

```sql
DESCRIBE TABLE lab.don_hang;
```

`DESCRIBE` returns each column's name, type, and default expression — the physical "shape" the
column store will lay out on disk.

**Example 4 — Count rows instantly at the metadata level.**

```sql
SELECT count() FROM lab.don_hang;   -- MergeTree answers count() from part metadata when possible
```

## 4. Tips & Tricks

- `SELECT 1` is the universal health check. It touches no tables and returns immediately.
- `system.*` tables are your window into the running system: `system.tables`, `system.columns`,
  `system.parts`, `system.settings`, `system.functions`. Memorize a few — they appear on the exam.
- Prefer `LowCardinality(String)` for low-distinctness string columns (like `city`, `product`).
  ClickHouse dictionary-encodes them, cutting storage and speeding up `GROUP BY`.
- ClickHouse reads at the granularity of **blocks/granules**, not rows. Making columns narrower
  (fewer bytes) means more of them fit per read — a real, measurable win.
- `FORMAT` controls output rendering (`FORMAT JSON`, `FORMAT PrettyCompact`, `FORMAT CSV`). Handy
  when you need machine-readable results from the HTTP interface.

## 5. Common Pitfalls (Exam Traps)

- **Confusing "column-oriented" with "key-value store".** Column orientation helps *scans and
  aggregations*, not single-row point lookups. ClickHouse can do a lookup by primary key, but that
  is not its strength.
- **Assuming one-wide-column-per-row storage improves things.** Adding wide columns (e.g. large
  `String`) to a table used for aggregation slows scans; columnar engines are optimized for it but
  not immune.
- **Thinking ClickHouse is a drop-in replacement for MySQL/Postgres.** The SQL is similar; the
  transaction model, update semantics, and join performance differ materially.
- **Believing clickhouse_connect talks the native TCP protocol by default.** Over HTTPS on port
  `8443`, use `secure=True` in `clickhouse_connect.get_client(...)`.
- **Treating `SELECT version()` output as a fixed string.** Versions change; never hard-code the
  server version in logic — query it.

## 6. Hands-on Lab

**Goal:** confirm connectivity to the repo's ClickHouse Cloud service and observe column-oriented
introspection. Environment: ClickHouse Cloud, `https://<host>:8443`, HTTP user `default`.

**Step 1 — Smoke test over HTTPS with curl** (mirrors [`first_setup_connect.sh`](../../first_setup_connect.sh)):

```bash
curl --user 'default:<password>' \
     --request POST \
     --data-binary 'SELECT 1' \
     https://<host>:8443
```

Expected output: `1`.

**Step 2 — Connect from Python** (mirrors [`lab_clickhouse_connect.py`](../../lab_clickhouse_connect.py)):

```python
import clickhouse_connect
from dotenv import load_dotenv
import os

load_dotenv()

client = clickhouse_connect.get_client(
    host=os.getenv("HOST"),
    user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"),
    secure=True,
)

print("Result: ", client.query("SELECT 1").result_set[0][0])
print("Version:", client.query("SELECT version()").result_set[0][0])
```

**Step 3 — Inspect the environment:**

```sql
SELECT version();
SELECT currentDatabase();
SHOW DATABASES;
```

**Step 4 — Run the repo query** in [`SQL/1-first_query.sql`](../../SQL/1-first_query.sql):

```sql
SELECT * FROM don_hang LIMIT 10;
```

(If `don_hang` does not exist yet, create it — see [Module 01 — First Queries](../01-getting-started/04-first-queries.md).)

## 7. Practice Exam Questions (with answers)

> These are original, **exam-style** questions — not leaked or official exam content.

**Q1.** Which property most directly explains ClickHouse's speed on aggregation queries over a few
columns of a wide table?

- A. Row-oriented storage with B-tree indexes
- B. Column-oriented storage combined with vectorized execution
- C. Full multi-version concurrency control on every row
- D. In-memory-only tables

**Answer: B.** Columnar layout means only the needed columns are read, and vectorized (SIMD)
execution processes many values per instruction. B-trees (A) suit point lookups; MVCC (C) is an OLTP
concern.

**Q2.** In one sentence, what does "vectorized execution" mean in ClickHouse?

**Answer:** The engine processes data in **blocks of many values (column vectors)** and applies
operations to the whole block using CPU **SIMD**, instead of one scalar value per function call.

**Q3.** True or False: ClickHouse is written in C++ and targets OLAP workloads.

**Answer: True.**

**Q4.** You need to count orders per city from `don_hang`. Which column would you make
`LowCardinality(String)` for best effect, and why?

**Answer:** `city` (and `product`). They have few distinct values, so dictionary encoding reduces
storage and accelerates `GROUP BY` and filtering.

## 8. References

- [ClickHouse Introduction](https://clickhouse.com/docs/en/intro)
- [ClickHouse `SELECT` clause](https://clickhouse.com/docs/en/sql-reference/statements/select)
- [LowCardinality data type](https://clickhouse.com/docs/en/sql-reference/data-types/lowcardinality)
- Repo: [`first_setup_connect.sh`](../../first_setup_connect.sh), [`lab_clickhouse_connect.py`](../../lab_clickhouse_connect.py)
- Next: [Architecture](02-architecture.md)
