# 03 — Bulk Loading Files

> Module: 06-data-ingestion | Difficulty: Intermediate | Study priority: High

## 1. Concept

Bulk loading means moving a **whole file** into a table in one (or few) large inserts. This is the
canonical way to ingest historical data and the path most exam scenarios use with the repo's
`don_hang.csv`.

The key idea that ties bulk loading to ClickHouse performance:

> Frequent tiny synchronous writes can create parts faster than background merges can consolidate them. Async inserts can combine multiple requests before a flush.

For a local file and a Cloud destination, use [FROM INFILE](../cloud/01-orders.sql). A server-side `file()` cannot see your laptop. For public object storage, see the [S3 exercise](../cloud/03-s3.sql).

Bulk loading is therefore about **large batches**, and there are four standard transport channels:
`clickhouse-client`, HTTP (`curl`), the Python `clickhouse_connect` client, and `clickhouse-local`
(for local conversion/ETL without a server).

## 2. Syntax & Key APIs

**clickhouse-client (native protocol):**

```bash
clickhouse-client --secure --port 9440 --host "$HOST" --user "$USER_NAME" --ask-password \
  --query "INSERT INTO don_hang FORMAT CSVWithNames" < don_hang.csv
```

**HTTP interface (`curl`, port 8443 / HTTPS):**

```bash
curl --user '<user>:<password>' \
  --data-binary @don_hang.csv \
  'https://<host>:8443/?query=INSERT%20INTO%20don_hang%20FORMAT%20CSVWithNames'
```

**Python `clickhouse_connect`:**

```python
import clickhouse_connect
client = clickhouse_connect.get_client(host="<host>", user="<user>",
                                       password="<password>", secure=True)
# client.insert(table, data, column_names=[...])  -- list-of-rows
# client.insert_df(table, dataframe)              -- pandas DataFrame
```

**clickhouse-local (no server, local ETL):**

```bash
clickhouse-local --query \
  "SELECT * FROM file('don_hang.csv', CSVWithNames) \
   INTO OUTFILE 'don_hang.parquet' FORMAT Parquet"
```

## 3. Worked Examples

Create the destination table, then load:

```sql
CREATE TABLE don_hang (
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
) ENGINE = MergeTree ORDER BY (city, order_time);
```

CLI bulk load and verify:

```bash
clickhouse-client --query "INSERT INTO don_hang FORMAT CSVWithNames" < don_hang.csv
clickhouse-client --query "SELECT count(), uniqExact(city) FROM don_hang"
```

HTTP bulk load with `--data-binary` (the `@` reads the file):

```bash
curl --user '<user>:<password>' --data-binary @don_hang.csv \
  'https://<host>:8443/?query=INSERT%20INTO%20don_hang%20FORMAT%20CSVWithNames'
```

Python bulk load (repo-aligned):

```python
import pandas as pd
from dotenv import load_dotenv
import os, clickhouse_connect

load_dotenv()
client = clickhouse_connect.get_client(
    host=os.getenv("HOST"), user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"), secure=True)

df = pd.read_csv("don_hang.csv")
df["order_time"] = pd.to_datetime(df["order_time"])
client.insert_df("don_hang", df)
print("rows:", client.query("SELECT count() FROM don_hang").result_set[0][0])
```

Check part health after loading:

```sql
SELECT count() AS parts, sum(rows) AS rows
FROM system.parts WHERE table='don_hang' AND active;
```

## 4. Tips & Tricks

- **Batch size:** target ~**100k–1M rows** (or 10 MB–1 GB) per insert. Bigger is better up to memory
  limits — split files larger than a few GB into chunks.
- Compress on the wire: `--data-binary @file.gz` with `Content-Encoding: gzip`, or CLI `--compression`.
  Compression often beats switching formats for speed.
- Load in **primary-key order** to avoid massive merges immediately after load.
- Use `clickhouse-local` to validate / convert / clean a file before it ever hits the server.
- After a big load, monitor `system.merges`; the merges will settle and part count will drop.
- On ClickHouse Cloud, HTTP and native TLS are both supported; keep `secure=True` in Python.

## 5. Common Pitfalls (Exam Traps)

- **Trap: "One row per insert is fine."** Frequent synchronous single-row inserts can overwhelm background merges.
- **Trap: confusing CLI vs HTTP bodies.** `clickhouse-client` reads the file on **stdin**; `curl`
  sends it as the **request body** with `--data-binary` (not `--data`, which mangles newlines).
- **Trap: port confusion.** HTTP is **8443/HTTPS** (Cloud) or **8123** (self-hosted HTTP); the native
  protocol uses **9440/9000**. Mixing them fails.
- **Trap: `INSERT ... FORMAT` from a file needs the format to match.** Loading `don_hang.csv` as
  `CSV` (no header handling) shifts the first data row.
- **Trap: `insert_df` needs matching types.** A pandas `object` column of dates must be converted to
  `datetime64` before insert.
- **Trap: too many parts error.** `TOO_MANY_PARTS` means inserts were too small/frequent, not that the
  server is out of memory.

## 6. Hands-on Lab

End-to-end load of `don_hang.csv` using all three channels and compare part counts.

```bash
# 1. Create the table (via HTTP)
curl --user '<user>:<password>' --data-binary \
  "CREATE TABLE don_hang (order_id UInt32, order_time DateTime, city LowCardinality(String), \
   product LowCardinality(String), quantity UInt8, unit_price UInt32) \
   ENGINE = MergeTree ORDER BY (city, order_time)" \
  'https://<host>:8443/'

# 2. Bulk load via HTTP
curl --user '<user>:<password>' --data-binary @don_hang.csv \
  'https://<host>:8443/?query=INSERT%20INTO%20don_hang%20FORMAT%20CSVWithNames'

# 3. Verify
curl --user '<user>:<password>' --data-binary \
  "SELECT count(), uniqExact(city) FROM don_hang" 'https://<host>:8443/'
```

Part-count experiment — observe the harm of many small inserts:

```sql
-- Part A: 10 small inserts
INSERT INTO don_hang VALUES (1, now(), 'Ha Noi', 'Banh mi', 1, 25000);
-- ... repeat 10x ...

-- Part B: one big insert
INSERT INTO don_hang
SELECT number+200000, now(), 'TP HCM', 'Tra sua', 1, 45000 FROM numbers(100000);

SELECT count() AS parts FROM system.parts WHERE table='don_hang' AND active;
-- Fewer parts for the big batch, despite many more rows.
```

## 7. Practice Exam Questions (with answers)

> **Exam-style practice questions — not leaked or official exam content.**

**Q1.** What is the recommended batch size for bulk inserts into ClickHouse?
A) 1–10 rows  B) 100–1,000 rows  C) ~100,000–1,000,000 rows  D) Exactly 10,000,000 rows
**Answer: C.** Large batches amortize part creation and merge overhead.

**Q2.** Why do many small `INSERT`s hurt performance?
A) They corrupt data  B) They create too many parts, overwhelming merges and slowing queries
C) They disable the cache  D) They require replication
**Answer: B.** Part proliferation is the root cause (`TOO_MANY_PARTS`).

**Q3.** Which `curl` flag correctly posts a CSV file as the request body?
A) `--data "..."`  B) `--data-binary @file`  C) `-d file`  D) `--upload-file`
**Answer: B.** `--data-binary` preserves newlines and binary content; `@file` reads from disk.

**Q4.** Which tool lets you transform a file locally with no running server?
A) `clickhouse-client`  B) `clickhouse-local`  C) `clickhouse-backup`  D) `clickhouse-keeper`
**Answer: B.** `clickhouse-local` runs the engine in-process for local ETL.

**Q5.** After a large load, part count is high. What should you expect/check?
A) Automatic merges reduce it over time  B) Data loss  C) Manual `OPTIMIZE` is mandatory
D) Server restart required
**Answer: A.** Background merges consolidate parts; monitor `system.merges`.

**Q6.** In Python, which call loads a pandas DataFrame directly?
A) `client.query()`  B) `client.command()`  C) `client.insert_df()`  D) `client.query_df()`
**Answer: C.** `insert_df` maps DataFrame columns to the table.

**Q7.** A `TOO_MANY_PARTS` error indicates a problem with…
A) Disk space  B) Insert frequency/size  C) Network  D) Authorization
**Answer: B.** It means too many small parts were created by too many small inserts.

## 8. References

- Official docs: *HTTP Interface* — `https://clickhouse.com/docs/en/interfaces/http`
- Official docs: *clickhouse-local* — `https://clickhouse.com/docs/en/operations/utilities/clickhouse-local`
- Official docs: *clickhouse-client* — `https://clickhouse.com/docs/en/interfaces/cli`
- Related topics: [02-input-formats.md](02-input-formats.md), [05-clickhouse-connect-python.md](05-clickhouse-connect-python.md)
