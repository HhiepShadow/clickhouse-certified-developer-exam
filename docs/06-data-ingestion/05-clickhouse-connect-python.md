# 05 — clickhouse-connect (Python)

> Module: 06-data-ingestion | Difficulty: Intermediate | Study priority: High

## 1. Concept

`clickhouse_connect` is the official Python client for ClickHouse. It speaks the **HTTP(S)**
protocol and returns NumPy-backed result sets, so it integrates cleanly with pandas. It is the
client used in this repo ([`lab_clickhouse_connect.py`](../../lab_clickhouse_connect.py)) and the one
you will most likely be asked about on the exam.

Two surfaces to know:

- **Sync client** — `clickhouse_connect.get_client(...)` returns a `Client`.
- **Async client** — `await clickhouse_connect.get_async_client(...)` for
  `asyncio` pipelines.

Core methods:

| Method | Purpose |
| --- | --- |
| `client.query(sql)` | Run SELECT; returns a `QueryResult` (`.result_set`, `.column_names`) |
| `client.query_df(sql)` | Run SELECT; return a pandas `DataFrame` |
| `client.command(sql)` | Run DDL/DML (no result set); returns a string summary |
| `client.insert(table, data, column_names=...)` | Insert rows (list of tuples/lists) |
| `client.insert_df(table, df)` | Insert a pandas `DataFrame` |
| `client.insert_rows(...)` / `client.insert_np(...)` | Row/NumPy variants |

## 2. Syntax & Key APIs

Get a client against ClickHouse Cloud (HTTPS on 8443, `secure=True`):

```python
import clickhouse_connect
from dotenv import load_dotenv
import os

load_dotenv()

client = clickhouse_connect.get_client(
    host=os.getenv("HOST"),
    user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"),
    secure=True,          # use HTTPS/TLS (Cloud port 8443)
)

# Query -> QueryResult
result = client.query("SELECT count() FROM don_hang")
print(result.result_set[0][0])

# Query -> DataFrame
df = client.query_df("SELECT city, count() AS n FROM don_hang GROUP BY city")

# DDL / DML
client.command("CREATE TABLE IF NOT EXISTS t (id UInt32) ENGINE = MergeTree ORDER BY id")

# Insert list-of-rows
client.insert("t", [[1], [2], [3]], column_names=["id"])

# Insert DataFrame
client.insert_df("don_hang", df)
```

Async client:

```python
import asyncio, clickhouse_connect

async def main():
    client = await clickhouse_connect.get_async_client(
        host="<host>", user="<user>", password="<password>", secure=True)
    res = await client.query("SELECT 1")
    print(res.result_set)
    await client.close()

asyncio.run(main())
```

## 3. Worked Examples

Extend the repo's lab script to load `don_hang.csv` end to end:

```python
"""Load don_hang.csv into ClickHouse and print a summary.

Reads credentials from .env and uses clickhouse_connect over HTTPS.
"""
import os
import pandas as pd
import clickhouse_connect
from dotenv import load_dotenv


def get_client() -> "clickhouse_connect.driver.client.Client":
    """Build a clickhouse_connect client from environment variables."""
    load_dotenv()
    return clickhouse_connect.get_client(
        host=os.getenv("HOST"),
        user=os.getenv("USER_NAME"),
        password=os.getenv("PASSWORD"),
        secure=True,
    )


def ensure_table(client) -> None:
    """Create the don_hang table if it does not exist."""
    client.command(
        """
        CREATE TABLE IF NOT EXISTS don_hang (
            order_id   UInt32,
            order_time DateTime,
            city       LowCardinality(String),
            product    LowCardinality(String),
            quantity   UInt8,
            unit_price UInt32
        ) ENGINE = MergeTree
        ORDER BY (city, order_time)
        """
    )


def load_csv(client, path: str = "don_hang.csv") -> int:
    """Read the CSV with pandas and insert it via insert_df; return row count."""
    df = pd.read_csv(path)
    df["order_time"] = pd.to_datetime(df["order_time"])
    client.insert_df("don_hang", df)
    return len(df)


def main() -> None:
    client = get_client()
    ensure_table(client)
    n = load_csv(client, "don_hang.csv")
    total = client.query("SELECT count() FROM don_hang").result_set[0][0]
    print(f"Inserted {n} rows; table now holds {total} rows.")
    top = client.query_df(
        "SELECT city, sum(quantity * unit_price) AS revenue "
        "FROM don_hang GROUP BY city ORDER BY revenue DESC"
    )
    print(top)


if __name__ == "__main__":
    main()
```

Insert a batch with explicit column names (avoids positional mistakes):

```python
rows = [
    [4001, "2026-04-01 09:00:00", "Ha Noi", "Banh mi", 2, 25000],
    [4002, "2026-04-01 09:05:00", "Da Nang", "Ca phe", 1, 35000],
]
client.insert(
    "don_hang",
    rows,
    column_names=["order_id", "order_time", "city", "product", "quantity", "unit_price"],
)
```

## 4. Tips & Tricks

- `secure=True` selects HTTPS; ClickHouse Cloud uses port **8443**, so you usually do not set `port`.
- Use `client.command()` for DDL and `client.query()` for anything returning rows.
- `query_df()` returns a pandas `DataFrame`; `query()` returns a lightweight `QueryResult` with
  `.result_set`, `.column_names`, and `.summary`.
- `insert_df` infers ClickHouse types from the DataFrame; convert date/datetime columns first.
- For very large inserts, pass a generator or chunk the DataFrame — do not build one giant list of
  Python objects in memory.
- Reuse one `client` per process; it pools HTTP connections. Create a new client per thread only if
  you must.
- Prefer `insert_df` for DataFrames and `insert` with `column_names` for tuple batches.

## 5. Common Pitfalls (Exam Traps)

- **Trap: `secure=False` against Cloud.** Cloud requires TLS; the connection is refused or times out.
- **Trap: confusing `query` and `command`.** `command()` is for statements with no result set; using it
  for `SELECT` returns nothing useful.
- **Trap: forgetting `column_names`.** `client.insert` maps positionally when the table's column order
  differs from your data.
- **Trap: relying on `query`.result_set shape.** It is a list of rows (tuples/lists), not a DataFrame.
- **Trap: leaking clients.** Long-running apps should `await client.close()` (async) or reuse the sync
  client rather than creating one per call.
- **Trap: passing `None` for a non-`Nullable` column.** Inserts fail; ensure `Nullable` columns or fill
  values first.

## 6. Hands-on Lab

Run the extended script from section 3. Then inspect parts created by the Python insert.

```bash
# From the repo root, using the venv that has clickhouse_connect installed
python lab_clickhouse_connect.py          # original smoke test: SELECT 1
python load_don_hang.py                   # the extended bulk loader (save section 3 to this file)
```

Verify in Python that the DataFrame round-trips:

```python
df = client.query_df("SELECT * FROM don_hang ORDER BY order_id LIMIT 5")
print(df.dtypes)
print(df.head())
```

## 7. Practice Exam Questions (with answers)

> **Exam-style practice questions — not leaked or official exam content.**

**Q1.** Which call creates a clickhouse_connect client for ClickHouse Cloud?
A) `get_client(host=..., secure=False)`  B) `get_client(host=..., user=..., password=..., secure=True)`
C) `Client.connect(port=8123)`  D) `clickhouse_connect.connect_native(...)`
**Answer: B.** Cloud requires TLS (`secure=True`) and credentials.

**Q2.** Which method returns a pandas DataFrame?
A) `query()`  B) `command()`  C) `query_df()`  D) `insert()`
**Answer: C.** `query_df()` converts the result set to a `DataFrame`.

**Q3.** Which method is appropriate for `CREATE TABLE ...`?
A) `query()`  B) `command()`  C) `query_df()`  D) `insert_df()`
**Answer: B.** `command()` is for DDL/DML with no result set.

**Q4.** Which method inserts a pandas DataFrame directly?
A) `client.insert()`  B) `client.insert_df()`  C) `client.query_df()`  D) `client.command_df()`
**Answer: B.** `insert_df()` maps DataFrame columns to the table.

**Q5.** Why does the repo pass `secure=True`?
A) To enable dedup  B) Because Cloud uses HTTPS/TLS on 8443  C) For async inserts  D) For Kafka
**Answer: B.** TLS is required to talk to ClickHouse Cloud's HTTP endpoint.

**Q6.** You must ingest from an `asyncio` service. Which API do you use?
A) `get_client`  B) `get_async_client`  C) `get_native_client`  D) `get_kafka_client`
**Answer: B.** `get_async_client` returns an async client for `asyncio`.

**Q7.** `client.insert("t", rows)` without `column_names`…
A) Errors always  B) Inserts positionally into the table's column order  C) Sorts the rows  D) Dedups
**Answer: B.** Without `column_names`, values map to the table's implicit column order.

## 8. References

- Official docs: *clickhouse-connect (Python)* — `https://clickhouse.com/docs/en/integrations/python`
- GitHub: *ClickHouse/clickhouse-connect* — `https://github.com/ClickHouse/clickhouse-connect`
- Repo file: [`lab_clickhouse_connect.py`](../../lab_clickhouse_connect.py)
- Related topics: [03-bulk-loading-files.md](03-bulk-loading-files.md), [01-insert-statements.md](01-insert-statements.md)
