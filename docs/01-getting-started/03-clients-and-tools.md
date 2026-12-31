# Clients & Tools

> Module: 01-getting-started | Difficulty: Beginner | Study priority: Medium

## 1. Concept

ClickHouse speaks several protocols and has official and third-party clients for each. Knowing which
tool to reach for — and which protocol it uses — is a recurring exam theme.

| Client / tool | Protocol | Use it for |
| --- | --- | --- |
| **`clickhouse-client`** | Native (TCP `9000`, TLS `9440`) | Interactive shell, scripting, fast bulk I/O |
| **HTTP interface** | HTTP(S) `8123`/`8443` | curl/HTTP apps, simple integration, Cloud access |
| **Play UI** | HTTP | Browser-based ad-hoc SQL against a server |
| **JDBC / ODBC** | HTTP or native | BI tools (Tableau, Power BI, Excel), legacy apps |
| **Python `clickhouse_connect`** | HTTP(S) (and native) | App integration, typed results, bulk inserts |
| **GUI tools (DBeaver, DataGrip)** | JDBC | Visual schema browsing and query editing |
| **ch-ui** | HTTP(S) | Lightweight web UI for Cloud/self-managed |

Two protocols underpin everything: the **native TCP protocol** (compact, fast, binary) and the
**HTTP interface** (universal, easy to proxy, TLS-friendly — the only HTTP path for Cloud).

## 2. Syntax & Key APIs

**`clickhouse-client` — interactive and scripted:**

```bash
# Interactive shell
clickhouse-client

# One-shot query
clickhouse-client --query "SELECT 1"

# Query a file / multi-line
clickhouse-client --multiquery < init.sql

# Connect to a TLS endpoint
clickhouse-client --host <host> --port 9440 --secure --user default --password <password>
```

**HTTP interface — curl:**

```bash
# Plain HTTP (local server)
curl 'http://localhost:8123/?query=SELECT%201'

# Cloud HTTPS
curl --user 'default:<password>' --data-binary 'SELECT 1' https://<host>:8443

# Send a whole SQL statement via POST body
curl --user 'default:<password>' --data-binary 'SELECT version()' https://<host>:8443
```

**Python `clickhouse_connect`:**

```python
import clickhouse_connect
from dotenv import load_dotenv
import os

load_dotenv()
client = clickhouse_connect.get_client(
    host=os.getenv("HOST"), user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"), secure=True,
)

# Simple query
print(client.query("SELECT 1").result_set)

# Parameterized query (safe against injection)
rows = client.query("SELECT * FROM lab.don_hang WHERE city = {c:String}",
                    parameters={"c": "Ha Noi"}).result_set
print(rows)
```

## 3. Worked Examples

**Example 1 — `clickhouse-client` formats.** Control output for humans vs machines:

```bash
clickhouse-client --query "SELECT 1 AS x" --format PrettyCompact
clickhouse-client --query "SELECT 1 AS x" --format JSON
clickhouse-client --query "SELECT 1 AS x" --format CSV
```

**Example 2 — HTTP with a `query` parameter and format:**

```bash
curl 'http://localhost:8123/?query=SELECT+1+FORMAT+JSON'
```

**Example 3 — Python: run `SELECT 1` and a real table query** (mirrors
[`lab_clickhouse_connect.py`](../../lab_clickhouse_connect.py)):

```python
print("Result: ", client.query("SELECT 1").result_set[0][0])

result = client.query("SELECT city, count() AS orders FROM don_hang GROUP BY city")
for row in result.result_set:
    print(row)
```

**Example 4 — Bulk insert with `clickhouse_connect`** (columnar data, the fast path):

```python
client.insert(
    "lab.don_hang",
    [[100, "2026-01-02 08:00:00", "Ha Noi", "Banh mi", 2, 25000]],
    column_names=["order_id","order_time","city","product","quantity","unit_price"],
)
```

**Example 5 — DBeaver/DataGrip connection settings** (JDBC, conceptually):

```text
Driver:   com.clickhouse.jdbc.ClickHouseDriver
URL:      jdbc:clickhouse://<host>:8443/default?ssl=true
User:     default
Password: <password>
```

## 4. Tips & Tricks

- **Use `clickhouse-client` for fast local work** and **HTTP/`clickhouse_connect` for app and Cloud
  access.** Cloud has no native plain port; use TLS `9440` or HTTPS `8443`.
- **Prefer parameterized queries** in `clickhouse_connect` (`{name:Type}`) over string interpolation —
  it prevents SQL injection and handles escaping.
- **Batch big inserts** with `clickhouse_connect.insert()` (columnar) rather than row-by-row for
  throughput.
- **`FORMAT`**: `PrettyCompact` for reading, `JSON`/`JSONEachRow` for machines, `CSV`/`TSV` for
  interoperability.
- **`--multiquery` / `-n`** lets a client run multiple statements in one invocation — useful for
  `CREATE` + `INSERT` + `SELECT` scripts.
- **Enable compression** in `clickhouse_connect` (`compress=True`, default) to cut bandwidth on Cloud.

## 5. Common Pitfalls (Exam Traps)

- **Assuming Cloud exposes the native port without TLS.** It does not — use `9440` with `--secure`
  or go over HTTPS `8443`.
- **Building SQL by concatenating user input** in `clickhouse_connect`. Use `parameters={...}`
  instead.
- **Confusing the ports:** `9000` native, `8123` HTTP, `9440` native+TLS, `8443` HTTP+TLS.
- **Using ODBC/JDBC when the HTTP interface is simpler** (or vice versa) without reason — know the
  trade-off.
- **Expecting `clickhouse-client` to work against an HTTPS-only endpoint on port 8123.** Wrong
  port/protocol combination.
- **Inserting row-by-row in Python.** It works but is slow; use the batch `insert()` API.

## 6. Hands-on Lab

**Goal:** connect to the repo's Cloud service through each available path.

**Step 1 — HTTP via curl** (repo [`first_setup_connect.sh`](../../first_setup_connect.sh)):

```bash
curl --user 'default:<password>' --request POST --data-binary 'SELECT 1' https://<host>:8443
```

**Step 2 — Native client over TLS (if installed):**

```bash
clickhouse-client --host <host> --port 9440 --secure --user default --password <password> \
  --query "SELECT version()"
```

**Step 3 — Python client** (repo [`lab_clickhouse_connect.py`](../../lab_clickhouse_connect.py)):

```bash
source path/to/venv/bin/activate
python lab_clickhouse_connect.py    # Expected: Result: 1
```

**Step 4 — Add a parameterized query in Python:**

```python
res = client.query(
    "SELECT count() FROM don_hang WHERE city = {c:String}",
    parameters={"c": "Ha Noi"},
)
print("Ha Noi orders:", res.result_set[0][0])
```

**Step 5 — Try `FORMAT` variations** over HTTP:

```bash
curl --user 'default:<password>' --data-binary 'SELECT 1 AS x FORMAT JSONEachRow' https://<host>:8443
```

**Deliverable:** a short list mapping each tool you used to the port/protocol it used.

## 7. Practice Exam Questions (with answers)

> Original, **exam-style** questions — not official exam content.

**Q1.** Which client uses the **native TCP protocol** by default?

- A. `curl`
- B. `clickhouse-client`
- C. `clickhouse_connect` (over HTTPS)
- D. Play UI

**Answer: B.** `clickhouse-client` uses native TCP (`9000`; `9440` with TLS).

**Q2.** In `clickhouse_connect`, how do you safely filter a query by a user-supplied value?

**Answer:** Use **parameters**: `client.query("SELECT ... WHERE city = {c:String}", parameters={"c": value})`.

**Q3.** Which port would a JDBC tool use to connect to a ClickHouse Cloud service, and with what
setting?

**Answer:** HTTPS `8443` with SSL enabled (e.g. `?ssl=true` in the JDBC URL).

**Q4.** Name two output formats suited to machine consumption and two suited to humans.

**Answer:** Machines: `JSON`/`JSONEachRow`, `CSV`. Humans: `PrettyCompact`, `Pretty`.

**Q5.** True or False: `clickhouse_connect` can insert data column-wise for better throughput.

**Answer: True** — `client.insert(table, data, column_names=[...])` with columnar `data` is the fast
path.

## 8. References

- [clickhouse-client](https://clickhouse.com/docs/en/interfaces/cli)
- [HTTP interface](https://clickhouse.com/docs/en/interfaces/http)
- [clickhouse-connect (Python)](https://clickhouse.com/docs/en/integrations/python)
- [JDBC driver](https://clickhouse.com/docs/en/integrations/java)
- [ODBC driver](https://clickhouse.com/docs/en/integrations/odbc)
- Next: [First Queries](04-first-queries.md)
