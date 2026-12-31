# First Queries

> Module: 01-getting-started | Difficulty: Beginner | Study priority: High

## 1. Concept

This topic establishes the **core working loop** you will repeat constantly:

```
connect  →  CREATE DATABASE  →  CREATE TABLE (MergeTree)  →  INSERT  →  SELECT  →  inspect  →  format
```

Each step maps to a piece of essential ClickHouse SQL:

- **`SELECT 1`** — the connectivity smoke test (no tables touched).
- **`CREATE DATABASE`** — namespaces for tables.
- **`CREATE TABLE ... ENGINE = MergeTree ORDER BY ...`** — the canonical column-store DDL; the
  `ORDER BY` key defines the (sparse) primary index.
- **`INSERT INTO ... VALUES ...`** — bulk, batch-oriented writes.
- **`SELECT ... FROM ...`** — reads; only referenced columns are scanned.
- **`SHOW` / `DESCRIBE`** — metadata introspection.
- **`FORMAT`** — controls result rendering (`JSON`, `CSV`, `PrettyCompact`, ...).

This topic is grounded in **this repository**: the curl example in
[`first_setup_connect.sh`](../../first_setup_connect.sh), the `.env` + `clickhouse_connect`
script [`lab_clickhouse_connect.py`](../../lab_clickhouse_connect.py), the first query
[`SQL/1-first_query.sql`](../../SQL/1-first_query.sql) (`SELECT * FROM don_hang LIMIT 10;`), and the
sample data [`don_hang.csv`](../../don_hang.csv).

## 2. Syntax & Key APIs

```sql
-- 0) Connectivity
SELECT 1;

-- 1) Database
CREATE DATABASE IF NOT EXISTS lab;

-- 2) Table (canonical MergeTree shape for don_hang)
CREATE TABLE IF NOT EXISTS lab.don_hang
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = MergeTree
ORDER BY (city, order_time);

-- 3) Insert (batch)
INSERT INTO lab.don_hang VALUES
  (1, '2026-01-01 08:00:00', 'Ha Noi', 'Banh mi', 4, 25000),
  (2, '2026-01-01 08:30:00', 'Da Nang', 'Ca phe',  2, 35000);

-- 4) Select
SELECT * FROM lab.don_hang LIMIT 10;

-- 5) Inspect
SHOW DATABASES;
SHOW TABLES FROM lab;
DESCRIBE TABLE lab.don_hang;

-- 6) Format
SELECT city, count() FROM lab.don_hang GROUP BY city FORMAT JSON;
```

## 3. Worked Examples

**Example 1 — `SELECT 1` over the repo's Cloud endpoint** (mirrors
[`first_setup_connect.sh`](../../first_setup_connect.sh)):

```bash
curl --user 'default:<password>' \
     --request POST \
     --data-binary 'SELECT 1' \
     https://<host>:8443
```

**Example 2 — `SELECT 1` from Python** (mirrors [`lab_clickhouse_connect.py`](../../lab_clickhouse_connect.py)):

```python
import clickhouse_connect
from dotenv import load_dotenv
import os

load_dotenv()
client = clickhouse_connect.get_client(
    host=os.getenv("HOST"), user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"), secure=True,
)
print("Result: ", client.query("SELECT 1").result_set[0][0])  # -> 1
```

**Example 3 — Create the table and load the repo CSV.** The CSV has a header row
(`order_id,order_time,city,product,quantity,unit_price`), so use `CSVWithNames`:

```sql
INSERT INTO lab.don_hang
FROM INFILE 'don_hang.csv'
FORMAT CSVWithNames;
```

**Example 4 — Run the repo's first query** ([`SQL/1-first_query.sql`](../../SQL/1-first_query.sql)):

```bash
clickhouse-client --host <host> --port 9440 --secure --user default --password <password> \
  --queries-file SQL/1-first_query.sql
```

```sql
SELECT * FROM don_hang LIMIT 10;
```

**Example 5 — Aggregation and formatting.**

```sql
SELECT product, sum(quantity * unit_price) AS revenue
FROM lab.don_hang
GROUP BY product
ORDER BY revenue DESC
FORMAT PrettyCompact;
```

## 4. Tips & Tricks

- **`IF NOT EXISTS`** on `CREATE` makes DDL scripts idempotent — safe to re-run.
- **Specify types explicitly** when loading CSV to avoid surprises; `CSVWithNames` reads the header
  and maps columns by name.
- **`LIMIT` on exploratory `SELECT *`** keeps output manageable (as in the repo's first query).
- **`DESCRIBE TABLE`** is your fastest schema check; `SHOW CREATE TABLE t` returns the full DDL.
- **Batch your inserts.** Load the whole CSV in one `INSERT`; avoid row-by-row inserts.
- Use **`LowCardinality(String)`** for `city`/`product` exactly as the repo schema does — smaller,
  faster `GROUP BY`.

## 5. Common Pitfalls (Exam Traps)

- **Omitting `ORDER BY` in a MergeTree DDL.** `MergeTree` requires an ordering key; without a sensible
  one, pruning is ineffective.
- **Loading the header as data.** Forgetting `CSVWithNames` inserts the header row or fails on type
  parsing.
- **Using `SELECT *` on wide tables in production.** It reads all columns; the repo uses it only with
  `LIMIT` for a quick look.
- **Quoting/escaping mistakes over HTTP.** `curl --data-binary 'SELECT 1'` avoids shell mangling;
  URL-encoding is needed in `?query=...` form.
- **Assuming `SELECT 1` requires a table.** It does not — it is schema-free and always valid.
- **Forgetting `secure=True` / `--secure`** when hitting Cloud over TLS.

## 6. Hands-on Lab

**Goal:** reproduce the repo's end-to-end first-query flow against ClickHouse Cloud.

**Step 1 — Connectivity.**

```bash
curl --user 'default:<password>' --request POST --data-binary 'SELECT 1' https://<host>:8443  # -> 1
python lab_clickhouse_connect.py                                                             # -> Result: 1
```

**Step 2 — Create schema.**

```sql
CREATE DATABASE IF NOT EXISTS lab;

CREATE TABLE IF NOT EXISTS lab.don_hang
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = MergeTree
ORDER BY (city, order_time);
```

**Step 3 — Load `don_hang.csv`.**

```sql
INSERT INTO lab.don_hang
FROM INFILE 'don_hang.csv'
FORMAT CSVWithNames;
```

**Step 4 — Run the first query** (repo [`SQL/1-first_query.sql`](../../SQL/1-first_query.sql)):

```sql
SELECT * FROM don_hang LIMIT 10;
```

**Step 5 — Inspect and aggregate.**

```sql
SHOW TABLES FROM lab;
DESCRIBE TABLE lab.don_hang;
SELECT city, count() AS orders FROM lab.don_hang GROUP BY city ORDER BY orders DESC;
```

**Step 6 (Python)** — confirm the load and read a summary:

```python
print("Rows:", client.query("SELECT count() FROM lab.don_hang").result_set[0][0])
for row in client.query("SELECT city, count() FROM lab.don_hang GROUP BY city").result_set:
    print(row)
```

**Deliverable:** a working `don_hang` table in the `lab` database with the CSV loaded, plus the
output of the first query and a per-city count.

## 7. Practice Exam Questions (with answers)

> Original, **exam-style** questions — not official exam content.

**Q1.** Which statement is the recommended connectivity smoke test that touches no tables?

- A. `DESCRIBE system.tables`
- B. `SELECT 1`
- C. `SHOW DATABASES`
- D. `SELECT * FROM system.numbers LIMIT 1`

**Answer: B.** `SELECT 1` is schema-free and always valid.

**Q2.** What does the `ORDER BY` clause do in a `MergeTree` table definition?

**Answer:** It defines the table's sort key and the **sparse primary index** used for granule-level
pruning at read time.

**Q3.** You load `don_hang.csv` which has a header row. Which input format avoids inserting the header
as data?

**Answer:** `CSVWithNames` (e.g. `INSERT INTO ... FORMAT CSVWithNames`).

**Q4.** How do you render a query result as JSON over the HTTP interface?

**Answer:** Append `FORMAT JSON` to the statement (e.g. `... GROUP BY city FORMAT JSON`).

**Q5.** Which command shows the columns and types of a table?

**Answer:** `DESCRIBE TABLE lab.don_hang;` (and `SHOW CREATE TABLE lab.don_hang;` for full DDL).

## 8. References

- [SELECT](https://clickhouse.com/docs/en/sql-reference/statements/select)
- [CREATE TABLE](https://clickhouse.com/docs/en/sql-reference/statements/create/table)
- [INSERT INTO](https://clickhouse.com/docs/en/sql-reference/statements/insert-into)
- [Formats (CSV, JSON, ...)](https://clickhouse.com/docs/en/interfaces/formats)
- Repo: [`SQL/1-first_query.sql`](../../SQL/1-first_query.sql), [`first_setup_connect.sh`](../../first_setup_connect.sh), [`lab_clickhouse_connect.py`](../../lab_clickhouse_connect.py)
- Previous: [Clients & Tools](03-clients-and-tools.md) | Next module: [Module 02 — Data Types](../02-data-types/README.md)
