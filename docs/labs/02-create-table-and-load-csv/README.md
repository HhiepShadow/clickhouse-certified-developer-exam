# Lab 02 — Create Table & Load CSV

> Exam domains: Data modeling & types; Data ingestion | Difficulty: Beginner | Estimated time: 30 min

## 1. Goal

Model the `don_hang.csv` F&B orders dataset as a ClickHouse table with **correct column types**, then load
it **two ways**:

1. the **HTTP interface** with `FORMAT CSVWithNames` (the equivalent of `clickhouse-client … FORMAT CSVWithNames`),
2. the **Python client** (`clickhouse_connect`) using `insert` and `insert_df`.

Finally, verify row counts and compute total revenue.

## 2. Prerequisites

- Lab 01 completed (database `don_hang_lab` exists).
- `don_hang.csv` at the repo root — **2,000 data rows** + 1 header row.
- Python client reachable via `./path/to/venv/bin/python`.
- For the `insert_df` variant: `pip install pandas` (not pre-installed).

## 3. Environment setup

```bash
cd /Users/mtt/Documents/devops/clickhouse
export HOST=$(grep '^HOST=' .env | cut -d= -f2-)
export PASSWORD=$(grep '^PASSWORD=' .env | cut -d= -f2-)
ls -l don_hang.csv
```

Type mapping decisions (the exam tests exactly this reasoning):

| CSV field | ClickHouse type | Why |
| --- | --- | --- |
| `order_id` | `UInt32` | Positive integer id, no negatives |
| `order_time` | `DateTime` | Timestamp without timezone |
| `city` | `LowCardinality(String)` | Only 3 distinct values → dictionary-encoded |
| `product` | `LowCardinality(String)` | Only 4 distinct values |
| `quantity` | `UInt8` | Small non-negative integer (0–255) |
| `unit_price` | `UInt32` | VND, positive integer |

## 4. Step-by-step instructions

### Step 1 — Create the `orders` table

```sql
CREATE TABLE IF NOT EXISTS don_hang_lab.orders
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

Run the same DDL over HTTP with
`curl --user "default:${PASSWORD}" --data-binary '<the CREATE above>' "https://${HOST}:8443"`.

### Step 2 — Load via the HTTP interface (`FORMAT CSVWithNames`)

`CSVWithNames` reads the header row and matches columns **by name**, so column order in the file does not
matter. The query goes in the URL; the CSV file is the request body.

```bash
curl --user "default:${PASSWORD}" \
     "https://${HOST}:8443/?query=INSERT%20INTO%20don_hang_lab.orders%20FORMAT%20CSVWithNames" \
     --data-binary @don_hang.csv
```

> **Native-client equivalent** (Cloud native protocol = TLS on port 9440):
> `clickhouse client --host "$HOST" --secure --port 9440 --user default --password "$PASSWORD" --query "INSERT INTO don_hang_lab.orders FORMAT CSVWithNames" < don_hang.csv`.
> **Offline:** `clickhouse-local --query "SELECT * FROM file('don_hang.csv','CSVWithNames') LIMIT 5"`.

### Step 3 — Load via the Python client (`insert`)

`client.insert` streams rows over the native protocol without needing pandas. Store rows as a list of
tuples; pass `column_names` explicitly.

```python
import os, csv
from dotenv import load_dotenv
import clickhouse_connect

COLS = ["order_id", "order_time", "city", "product", "quantity", "unit_price"]


def get_client():
    """Secure HTTPS client built from .env credentials."""
    load_dotenv()
    return clickhouse_connect.get_client(
        host=os.getenv("HOST"), user=os.getenv("USER_NAME"),
        password=os.getenv("PASSWORD"), secure=True,
    )


def read_rows(path):
    """Yield CSV rows as typed tuples for the native-protocol insert."""
    with open(path, newline="", encoding="utf-8") as fh:
        for r in csv.DictReader(fh):
            yield (int(r["order_id"]), r["order_time"], r["city"],
                   r["product"], int(r["quantity"]), int(r["unit_price"]))


def main():
    """Insert the CSV into don_hang_lab.orders via client.insert()."""
    client = get_client()
    try:
        rows = list(read_rows("don_hang.csv"))
        client.insert("orders", rows, column_names=COLS, database="don_hang_lab")
        print("inserted via insert():", len(rows))
    finally:
        client.close()


if __name__ == "__main__":
    main()
```

If you already loaded the file in Step 2, truncate before running this to avoid duplicates:

```sql
TRUNCATE TABLE don_hang_lab.orders;
```

### Step 4 — Load via the Python client (`insert_df`)

Requires pandas. This is the idiom most production ETL pipelines use.

```bash
./path/to/venv/bin/pip install pandas
```

```python
import os, pandas as pd
from dotenv import load_dotenv
import clickhouse_connect


def load_with_dataframe():
    """Read the CSV into a DataFrame and insert it with insert_df()."""
    load_dotenv()
    client = clickhouse_connect.get_client(
        host=os.getenv("HOST"), user=os.getenv("USER_NAME"),
        password=os.getenv("PASSWORD"), secure=True,
    )
    try:
        df = pd.read_csv("don_hang.csv", parse_dates=["order_time"])
        client.insert_df("orders", df, database="don_hang_lab")
        print("inserted via insert_df():", len(df))
    finally:
        client.close()


if __name__ == "__main__":
    load_with_dataframe()
```

> pandas type inference matches the table types closely: `order_time` parses to `datetime64`,
> integers stay integers. If a dtype mismatches, cast in pandas before insertion.

### Step 5 — Verify the load

```sql
SELECT count() AS rows FROM don_hang_lab.orders;                       -- 2000

SELECT * FROM don_hang_lab.orders ORDER BY order_id LIMIT 5;

SELECT
    min(order_time) AS first_order,
    max(order_time) AS last_order
FROM don_hang_lab.orders;

SELECT sum(quantity * unit_price) AS total_revenue FROM don_hang_lab.orders;
```

## 5. Expected output

```text
rows          = 2000
first_order   = 2026-01-01 08:00:00
last_order    = 2026-02-11 23:30:00
total_revenue = 220140000
```

First five rows:

```text
1  2026-01-01 08:00:00  Ha Noi   Banh mi  4  25000
2  2026-01-01 08:30:00  Da Nang  Ca phe   2  35000
3  2026-01-01 09:00:00  TP HCM   Tra sua  5  45000
4  2026-01-01 09:30:00  Ha Noi   Banh mi  3  25000
5  2026-01-01 10:00:00  Da Nang  Ca phe   1  35000
```

## 6. Verification

```sql
-- Row count and column types
SELECT count() FROM don_hang_lab.orders;

SELECT name, type
FROM system.columns
WHERE database = 'don_hang_lab' AND table = 'orders'
ORDER BY position;

-- Distinct cardinality confirms LowCardinality is worthwhile
SELECT uniqExact(city) AS cities, uniqExact(product) AS products FROM don_hang_lab.orders;
```

- `count()` returns exactly `2000`.
- `system.columns` shows `LowCardinality(String)` for `city`/`product` and the exact numeric widths.
- `total_revenue` = `220140000`.

If you loaded **both** Step 2 and Step 4 without truncating, `count()` will be `4000` — the data is
duplicated; run `TRUNCATE` and re-load once.

## 7. Cleanup

```sql
DROP TABLE IF EXISTS don_hang_lab.orders;
```

```bash
rm -f lab02_load.py
```

## 8. Challenge exercises

1. Add a computed column `revenue = quantity * unit_price` as a `MATERIALIZED` column and re-query it.
2. Load only rows where `city = 'Ha Noi'` using the HTTP interface (hint: `WHERE` is not allowed in
   `INSERT … FORMAT`; load into a staging table then `INSERT … SELECT`).
3. Change `city`/`product` to plain `String` and compare `system.columns` sizes for the column data.

## 9. Solutions

```sql
-- 1. MATERIALIZED column stores the derived value, computed on insert
ALTER TABLE don_hang_lab.orders
    ADD COLUMN revenue UInt64 MATERIALIZED quantity * unit_price;

SELECT city, sum(revenue) AS rev FROM don_hang_lab.orders GROUP BY city ORDER BY rev DESC;
```

```sql
-- 2. Filter on the server side after a raw load
CREATE TABLE don_hang_lab.orders_stage AS don_hang_lab.orders;
-- (re-run the curl load from Step 2 targeting orders_stage)
INSERT INTO don_hang_lab.orders
SELECT * FROM don_hang_lab.orders_stage WHERE city = 'Ha Noi';
DROP TABLE don_hang_lab.orders_stage;
```

```text
-- 3. LowCardinality stores a dictionary + compact coded column: much smaller
--    uncompressed/compressed footprint and faster GROUP BY than plain String.
```
