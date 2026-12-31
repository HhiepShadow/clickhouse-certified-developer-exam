# Integration Engines (Merge, Set, URL, Kafka, MySQL, PostgreSQL, S3, JDBC)

> Module: 03-table-engines | Difficulty: Intermediate | Study priority: Medium

## 1. Concept

Integration engines make **external data look like ClickHouse tables**. Two groups:

1. **Composed engines** — read from ClickHouse itself:
   - **`Merge`** — a virtual union of many tables matched by a regex; stores no data.
   - **`Set`** — an in-memory set of values, used as the right side of `IN` / some joins.
   - **`URL`** — reads/writes a file at an HTTP(S) URL in a given format.
2. **External-system engines** — connect ClickHouse to another system:
   - **`Kafka`** — consume messages from topics (streaming source, usually into a MergeTree via MV).
   - **`MySQL` / `PostgreSQL`** — read (and, for some, write) an external relational table.
   - **`S3`** — read files from S3-compatible object storage.
   - **`JDBC`** — generic JDBC source.

The exam expects **awareness** of each: what it does, its direction of data flow, and one short
example. You are not expected to run a live Kafka cluster.

## 2. Syntax & Key APIs

```sql
-- Merge: union of tables matching a regex (stores nothing)
ENGINE = Merge([db_name,] 'regexp');

-- Set: in-RAM set for IN / joins
ENGINE = Set;

-- URL: read/write over HTTP(S)
ENGINE = URL('https://host/path?query', 'Format');

-- Kafka: streaming consumer
ENGINE = Kafka
SETTINGS kafka_broker_list = 'host:9092',
         kafka_topic_list  = 'orders',
         kafka_group_name  = 'ch_orders',
         kafka_format      = 'JSONEachRow';

-- MySQL
ENGINE = MySQL('host:port', 'database', 'table', 'user', 'password');

-- PostgreSQL
ENGINE = PostgreSQL('host:port', 'database', 'table', 'user', 'password'[, 'schema']);

-- S3
ENGINE = S3('https://bucket.s3.region.amazonaws.com/key',
            'ACCESS_KEY', 'SECRET_KEY', 'Format');

-- JDBC
ENGINE = JDBC('jdbc:mysql://host:3306/?user=<user>&password=<password>',
              'external_db', 'external_table');
```

> **Never hard-code real credentials in docs or DDL.** Use named collections or placeholders
> (`<user>`, `<password>`) and fetch secrets from the environment (see `.env` in this repo).

## 3. Worked Examples

### 3.1 Merge — unify monthly order tables

```sql
-- orders_2026_01, orders_2026_02, ... share the same schema
CREATE TABLE orders_all AS orders_2026_01
ENGINE = Merge(currentDatabase(), '^orders_2026_');

SELECT city, count() FROM orders_all GROUP BY city;
```

### 3.2 Set — fast membership test

```sql
CREATE TABLE active_cities (city LowCardinality(String)) ENGINE = Set;
INSERT INTO active_cities SELECT DISTINCT city FROM orders;

SELECT count() FROM orders WHERE city IN active_cities;
```

### 3.3 URL — read a CSV over HTTP

```sql
CREATE TABLE remote_orders
(
    order_id UInt32, order_time DateTime, city LowCardinality(String),
    product LowCardinality(String), quantity UInt8, unit_price UInt32
)
ENGINE = URL('https://example.com/don_hang.csv', 'CSVWithNames');

SELECT city, sum(quantity * unit_price) AS revenue
FROM remote_orders GROUP BY city ORDER BY revenue DESC;
```

### 3.4 Kafka → MergeTree via MV (canonical streaming pattern)

```sql
CREATE TABLE orders_kafka
(
    order_id UInt32, order_time DateTime, city LowCardinality(String),
    product LowCardinality(String), quantity UInt8, unit_price UInt32
)
ENGINE = Kafka
SETTINGS kafka_broker_list = 'broker:9092',
         kafka_topic_list  = 'orders',
         kafka_group_name  = 'ch_orders',
         kafka_format      = 'JSONEachRow';

CREATE TABLE orders
(order_id UInt32, order_time DateTime, city LowCardinality(String),
 product LowCardinality(String), quantity UInt8, unit_price UInt32)
ENGINE = MergeTree ORDER BY (city, order_time);

CREATE MATERIALIZED VIEW orders_mv TO orders AS
SELECT * FROM orders_kafka;      -- the Kafka table itself stores no long-term data
```

### 3.5 MySQL / PostgreSQL — query an external table

```sql
-- MySQL
CREATE TABLE mysql_customers
(customer_id UInt64, name String, city String)
ENGINE = MySQL('mysql-host:3306', 'shop', 'customers', '<user>', '<password>');

-- PostgreSQL
CREATE TABLE pg_customers
(customer_id UInt64, name String, city String)
ENGINE = PostgreSQL('pg-host:5432', 'shop', 'customers', '<user>', '<password>', 'public');

-- Query it directly (ClickHouse pushes down what it can)
SELECT city, count() FROM mysql_customers GROUP BY city;
```

### 3.6 S3 and JDBC (awareness)

```sql
-- S3: read Parquet from object storage
CREATE TABLE s3_orders
(order_id UInt32, order_time DateTime, city String, quantity UInt8)
ENGINE = S3('https://my-bucket.s3.ap-southeast-1.amazonaws.com/orders/*.parquet',
            '<key_id>', '<key_secret>', 'Parquet');

-- JDBC: generic relational source
CREATE TABLE jdbc_orders
(order_id UInt64, city String)
ENGINE = JDBC('jdbc:mysql://db-host:3306/shop?user=<user>&password=<password>',
              'shop', 'orders');
```

## 4. Tips & Tricks

- **Direction of flow:** `Kafka`, `MySQL`, `PostgreSQL`, `S3`, `URL`, `JDBC` are **sources**;
  `Kafka` can also be a sink; `Merge`/`Set` are read helpers.
- For streaming, always pair `Kafka` with a **MergeTree + MV** — the Kafka table is a transport, not
  storage.
- Prefer **named collections** to hold external credentials instead of inline literals.
- `Merge` needs identical/near-identical schemas; it does not transform data.
- `URL`/`S3` accept globs/patterns for many files; combine with `format` and compression suffixes.
- For one-off external reads, table functions (`url()`, `s3()`, `mysql()`, `postgresql()`) are often
  lighter than creating an engine table.

## 5. Common Pitfalls (Exam Traps)

- **Kafka stores data durably?** No — it consumes and forgets; persistence comes from the target
  MergeTree.
- **`Merge` stores data?** No — it is a **virtual view** over other tables; you cannot insert into it
  meaningfully.
- **`Set` holds only values, not full rows** (used for `IN`/semi-joins). It is in RAM and small by
  design.
- **MySQL/PostgreSQL engines** are not a bulk-ETL replacement — heavy scans push down poorly; ingest
  into a MergeTree for analytics.
- **Credentials in plaintext** in DDL are a security smell; use named collections/roles.
- **`S3` vs the `s3()` table function** — the engine creates a persistent table definition; the
  function is ad-hoc. Both read the same objects.
- **URL/S3 access permissions** fail before SQL semantics do — check networking/credentials first.

## 6. Hands-on Lab

1. Create `orders_2026_01`, `orders_2026_02` (same schema) and an `orders_all` (`Merge`) over them;
   insert a couple of rows and query the union.
2. Create an `active_cities` (`Set`) and use it in an `IN` filter.
3. Create a `URL` table pointing at a small public CSV and aggregate it (skip on restricted
   networks).
4. Sketch the Kafka → MV → MergeTree pipeline and explain where durability comes from.

```python
import clickhouse_connect, os
from dotenv import load_dotenv
load_dotenv()
c = clickhouse_connect.get_client(host=os.getenv("HOST"),
    user=os.getenv("USER_NAME"), password=os.getenv("PASSWORD"), secure=True)

# Set engine example (fully runnable)
c.command("CREATE TABLE IF NOT EXISTS active_cities (city LowCardinality(String)) ENGINE = Set")
c.command("INSERT INTO active_cities SELECT DISTINCT city FROM orders")
print(c.query("SELECT count() FROM orders WHERE city IN active_cities").result_set)
```

## 7. Practice Exam Questions (with answers)

> **Original, exam-style questions** — not leaked or official content.

**Q1.** Does the `Merge` engine store data?
**A.** No — it is a virtual union (view) over tables matching a regex.

**Q2.** What is the Kafka engine normally combined with, and why?
**A.** A MergeTree table + materialized view; the Kafka engine consumes messages and the MV writes
them to durable storage (Kafka engine itself is a transport).

**Q3.** Which engine is a simple in-RAM set used on the right side of `IN`?
**A.** `Set`.

**Q4.** Write a one-line engine clause to read a CSV from an HTTPS URL.
**A.** `ENGINE = URL('https://example.com/data.csv', 'CSVWithNames')`.

**Q5.** How do you connect to a PostgreSQL table `public.customers`?
**A.** `ENGINE = PostgreSQL('host:5432', 'db', 'customers', '<user>', '<password>', 'public')`.

**Q6.** What is the recommended way to supply credentials for external engines?
**A.** Named collections (or environment/secret management) rather than inline literals.

**Q7.** Which is better for reading many Parquet files in S3 for a repeated query: the `S3` engine
table or the `s3()` table function?
**A.** The `S3` engine table if the access pattern is recurring (a persistent definition); the
`s3()` function for ad-hoc reads. Both read the same objects.

## 8. References

- ClickHouse docs — Merge engine: <https://clickhouse.com/docs/en/engines/table-engines/special/merge>
- ClickHouse docs — Set engine: <https://clickhouse.com/docs/en/engines/table-engines/special/set>
- ClickHouse docs — URL engine: <https://clickhouse.com/docs/en/engines/table-engines/special/url>
- ClickHouse docs — Kafka engine: <https://clickhouse.com/docs/en/engines/table-engines/integrations/kafka>
- ClickHouse docs — MySQL/PostgreSQL/S3/JDBC engines:
  <https://clickhouse.com/docs/en/engines/table-engines/integrations>
- Next: [04-choosing-an-engine](../04-choosing-an-engine.md)
