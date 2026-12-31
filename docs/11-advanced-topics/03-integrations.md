# Integrations

> Module: 11-advanced-topics | Difficulty: advanced | Study priority: **awareness**.

## 1. Concept

ClickHouse is designed to sit at the centre of a data platform. Integrations come in three flavours:

1. **Engine tables** — a table whose `ENGINE` is a foreign system, so it behaves like a ClickHouse table but
   reads/writes the external source: `Kafka`, `S3`, `MySQL`, `PostgreSQL`, `JDBC`, `ODBC`, `HDFS`, `URL`, ...
   Most are *read-only* consumption points used together with a `MergeTree` destination and a materialized view.
2. **Table functions** — ad-hoc, table-less access from inside a `SELECT`: `remote()`, `url()`, `s3()`,
   `mysql()`, `postgresql()`, `file()`, `numbers()`. Perfect for exploration and one-off loads.
3. **Consumers** — external tools that read ClickHouse: BI/visualisation (Grafana, Superset, Metabase), JDBC/ODBC
   drivers, and language clients (`clickhouse_connect`).

**Named collections** (`CREATE NAMED COLLECTION`) store endpoint/credential parameters once and reference them by
name, avoiding secrets in every DDL statement.

## 2. Syntax & Key APIs

**Kafka: engine + materialized view into MergeTree**

```sql
-- Destination storage
CREATE TABLE shop.orders_kafka_queue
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

-- Kafka consumer (read-only, does not store data long-term)
CREATE TABLE shop.orders_kafka
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = Kafka
SETTINGS
    kafka_broker_list = 'broker:9092',
    kafka_topic_list = 'orders',
    kafka_group_name = 'ch_orders_consumer',
    kafka_format = 'JSONEachRow';

-- Pump new messages into the destination
CREATE MATERIALIZED VIEW shop.mv_orders_kafka TO shop.orders_kafka_queue AS
SELECT * FROM shop.orders_kafka;
```

**S3: table function + engine**

```sql
-- Ad-hoc read straight from S3 (CSV matching don_hang.csv)
SELECT city, sum(quantity * unit_price) AS revenue
FROM s3(
    'https://<bucket>.s3.amazonaws.com/orders/don_hang.csv',
    '<access_key_id>', '<secret_access_key>',
    'CSVWithNames'
)
GROUP BY city;

-- Persistent S3-backed table (useful to INSERT new objects / read a prefix)
CREATE TABLE shop.orders_s3
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = S3('https://<bucket>.s3.amazonaws.com/orders/*.csv',
            '<access_key_id>', '<secret_access_key>', 'CSVWithNames');
```

**MySQL / PostgreSQL: engine + table functions**

```sql
-- Engine: a table that proxies a remote MySQL table
CREATE TABLE shop.orders_mysql
(
    order_id   UInt32,
    order_time DateTime,
    city       String,
    product    String,
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = MySQL('mysql-host:3306', 'shop', 'orders', 'user', '<password>');

-- Table functions for ad-hoc joins
SELECT o.city, m.region
FROM shop.orders AS o
JOIN mysql('mysql-host:3306', 'shop', 'city_region', 'user', '<password>') AS m
  ON o.city = m.city;

SELECT * FROM postgresql('pg-host:5432', 'shop', 'orders', 'user', '<password>');
```

**Table functions summary**

| Function | Reads from |
| --- | --- |
| `remote('host:port', db, table[, user, pwd])` | Another ClickHouse server |
| `url('https://...', 'Format')` | Any HTTP(S) URL |
| `s3('url', key, secret, 'Format')` | AWS S3 / S3-compatible object storage |
| `mysql(...)` / `postgresql(...)` | MySQL / PostgreSQL |
| `file('path', 'Format')` | Local files on the ClickHouse server |
| `numbers(N)` / `numbers(start, end)` | Generated, in-memory sequence |

**Named collections**

```sql
CREATE NAMED COLLECTION orders_s3 AS
    url   = 'https://<bucket>.s3.amazonaws.com/orders/*.csv',
    access_key_id = '<access_key_id>',
    secret_access_key = '<secret_access_key>',
    format = 'CSVWithNames';

SELECT * FROM s3(orders_s3);           -- reference by name
SELECT * FROM s3(orders_s3, 'CSV');    -- override format
```

**BI tools.** Grafana, Superset and Metabase all connect via the **ClickHouse HTTP interface (8123/8443)** or the
**native TCP port (9000)** using the official ClickHouse SQLAlchemy/HTTP drivers; they read normal tables or
views. ClickHouse Cloud is reachable over HTTPS 8443 with the `default` user (see the repo `.env`).

## 3. Worked Examples

**Kafka → ClickHouse pipeline (end to end).** `orders_kafka` (engine) consumes JSON; `mv_orders_kafka` inserts
each new batch into `orders_kafka_queue` (MergeTree). Query the MergeTree, never the Kafka table, for analytics.

**CSV from URL / S3 into a table.**

```sql
INSERT INTO shop.orders_kafka_queue
SELECT * FROM url('https://example.com/don_hang.csv', 'CSVWithNames');

INSERT INTO shop.orders_kafka_queue
SELECT * FROM s3(orders_s3);
```

**Join ClickHouse with MySQL** as shown above — the table function makes the remote table queryable inline.

## 4. Tips & Tricks

- For streaming sources (Kafka), the canonical pattern is **Engine → Materialized View → MergeTree**. The
  engine table is transient; the MergeTree is the durable store you query.
- Prefer **named collections** for S3/URL credentials so secrets aren't duplicated across DDL.
- Read the *format* argument carefully: `CSV` vs `CSVWithNames`, `JSONEachRow`, `Parquet`, `TSVWithNames`.
- Table functions are ideal for ELT: `INSERT ... SELECT FROM s3(...)` / `url(...)`.
- `remote()` (table function) is for ad-hoc cross-server reads; the `Distributed` engine (topic 02) is the
  managed, always-on routing layer.
- Always use `<placeholder>` for credentials in docs; keep real values in `.env` / named collections.

## 5. Common Pitfalls (Exam Traps)

- **Querying the Kafka engine table directly** for analytics — it is a consumer, not durable storage; use the
  destination MergeTree.
- **Confusing the S3 *engine* with the S3 *table function*** — the engine is a persistent table object; the
  function is used inline in a query.
- **Storing secrets inline in DDL** instead of named collections (security smell; also an exam "best practice"
  trap).
- **Format mismatch** (`CSV` vs `CSVWithNames`) causes wrong columns / parse errors.
- **`remote()` vs `Distributed`** — different mechanisms; `remote()` needs host/port, `Distributed` needs a
  cluster name.
- **Assuming MySQL/PostgreSQL engines are fast for large scans** — they push down some predicates but are best
  for lookups/small tables; ClickHouse-native storage is for analytics at scale.

## 6. Hands-on Lab

Goal: interact with external sources using table functions (no external service required for the first part).

```sql
-- 1) Load the repo dataset via the file() table function (path is server-side)
INSERT INTO shop.orders_local
SELECT * FROM file('don_hang.csv', 'CSVWithNames');

-- 2) A query that reads the same file inline
SELECT city, sum(quantity * unit_price) AS revenue
FROM file('don_hang.csv', 'CSVWithNames')
GROUP BY city ORDER BY revenue DESC;

-- 3) If you have S3/MinIO (replace placeholders), read objects by prefix
SELECT count() FROM s3(
    'https://<bucket>.s3.amazonaws.com/orders/*.csv',
    '<access_key_id>', '<secret_access_key>', 'CSVWithNames');

-- 4) (Optional) Kafka pipeline skeleton
--    Create shop.orders_kafka (Kafka engine) + shop.mv_orders_kafka
--    (MV) -> shop.orders_local, then produce messages and watch rows appear.
```

Expected: step 1/2 reproduce the `don_hang` data and its per-city revenue; steps 3–4 demonstrate the external
patterns (authoritative when a real endpoint is configured).

## 7. Practice Exam Questions (with answers)

> Exam-style, original questions (not leaked exam content).

**Q1.** Which pattern ingests a Kafka topic into durable ClickHouse storage?
**Answer:** A `Kafka` **engine** table, feeding a `MergeTree` table through a **materialized view**
(`Kafka` → MV → `MergeTree`).

**Q2.** What is the difference between the `s3()` table function and the `S3` table engine?
- A) No difference
- B) The function is used inline in a query; the engine creates a persistent table object
- C) The function writes, the engine reads
- D) The engine needs no credentials

**Answer: B.**

**Q3.** Which table function queries another ClickHouse server ad-hoc?
**Answer:** `remote('host:port', database, table[, user, password])`.

**Q4.** What problem do **named collections** solve?
**Answer:** They store connection parameters/credentials once and let you reference them by name, avoiding
copying secrets into every table function/engine DDL.

**Q5.** Which is the recommended way to join ClickHouse data with a MySQL table without copying it first?
**Answer:** The `mysql(...)` table function (or `MySQL` engine table) in a join.

**Q6.** True/False: You should run analytics directly against a `Kafka` engine table.
**Answer: False.** It is a transient consumer; query the destination `MergeTree` instead.

**Q7.** Name two ways BI tools such as Grafana/Superset/Metabase connect to ClickHouse.
**Answer:** Via the HTTP interface (8123, or HTTPS 8443 on Cloud) and/or the native TCP port (9000), using the
official ClickHouse drivers/SQLAlchemy dialect.

**Q8.** Which table function reads a local file on the ClickHouse server?
**Answer:** `file('path', 'Format')`.

## 8. References

- ClickHouse docs — *Integrations*: Kafka, S3 (engine + table function), MySQL, PostgreSQL, JDBC/ODBC.
- ClickHouse docs — *Table functions*: `remote`, `url`, `s3`, `mysql`, `postgresql`, `file`, `numbers`.
- ClickHouse docs — *Named collections* (`CREATE NAMED COLLECTION`).
- Previous topic: [`02-distributed-ddl-and-clusters.md`](02-distributed-ddl-and-clusters.md)
- Module index: [`README.md`](README.md)
- Related: ingestion patterns — [`../06-data-ingestion`](../06-data-ingestion/)
