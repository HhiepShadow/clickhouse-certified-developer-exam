# ClickHouse Cloud

> Module: 01-getting-started | Difficulty: Beginner | Exam weight: Medium

## 1. Concept

**ClickHouse Cloud** is the fully managed ClickHouse service. You create a **service** (a running
cluster) in a chosen region and cloud provider, and Cloud handles provisioning, replication,
upgrades, backups, and scaling for you. You just connect and run SQL.

Key facts to internalize:

- **A service is a ClickHouse cluster.** Cloud abstracts sharding/replication behind a single
  connection endpoint, but internally the same MergeTree/Replicated engines run.
- **Connection is over HTTPS (TLS) on port `8443`.** There is no plain HTTP for Cloud endpoints.
  The native protocol with TLS uses port `9440`.
- **The connection string / host** looks like `<service-id>.<region>.<provider>.clickhouse.cloud`
  (for example, an `*.aws.clickhouse.cloud` host in a given region).
- **Credentials:** createdAt you get a `default` user and password; you should create dedicated
  users/roles for applications (see [Module 10](../10-security-access-control/README.md)).
- **Region choice matters** for latency and data residency (e.g. `ap-southeast-1` for Southeast Asia).

This repository's lab service is exactly such a Cloud service, contacted over HTTPS at
`https://<host>:8443` with the `default` user stored in `.env`.

## 2. Syntax & Key APIs

**Connect with the HTTP interface (curl), as in the repo** — see
[`first_setup_connect.sh`](../../first_setup_connect.sh):

```bash
curl --user 'default:<password>' \
     --request POST \
     --data-binary 'SELECT 1' \
     https://<host>:8443
```

**Connect with `clickhouse-client` over TLS:**

```bash
clickhouse-client \
  --host <host> --port 9440 --secure \
  --user default --password <password> \
  --query "SELECT version()"
```

**Connect with Python `clickhouse_connect`** — see [`lab_clickhouse_connect.py`](../../lab_clickhouse_connect.py):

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
```

**`.env` file** (placeholders shown — never commit real secrets):

```text
USER_NAME=<user>
PASSWORD=<password>
HOST=<host>
```

## 3. Worked Examples

**Example 1 — Verify the Cloud endpoint returns data.**

```bash
curl --user 'default:<password>' --data-binary 'SELECT version()' https://<host>:8443
```

**Example 2 — Run SQL and get JSON back.**

```bash
curl --user 'default:<password>' \
     --data-binary 'SELECT 1 AS ok FORMAT JSON' \
     https://<host>:8443
```

**Example 3 — Use a database and create a table over HTTPS.**

```bash
curl --user 'default:<password>' --data-binary "CREATE DATABASE IF NOT EXISTS lab" https://<host>:8443
```

```bash
curl --user 'default:<password>' --data-binary "
CREATE TABLE IF NOT EXISTS lab.don_hang
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
) ENGINE = MergeTree ORDER BY (city, order_time)" https://<host>:8443
```

**Example 4 — Load the repo CSV into the Cloud table** via the Python client:

```python
import csv, clickhouse_connect
from dotenv import load_dotenv
import os

load_dotenv()
client = clickhouse_connect.get_client(
    host=os.getenv("HOST"), user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"), secure=True,
)

with open("don_hang.csv") as f:
    rows = list(csv.DictReader(f))

# Insert as column-oriented data
client.insert(
    "lab.don_hang",
    [[int(r["order_id"]) for r in rows],
     [r["order_time"] for r in rows],
     [r["city"] for r in rows],
     [r["product"] for r in rows],
     [int(r["quantity"]) for r in rows],
     [int(r["unit_price"]) for r in rows]],
    column_names=["order_id","order_time","city","product","quantity","unit_price"],
)
print("Inserted:", client.query("SELECT count() FROM lab.don_hang").result_set[0][0])
```

## 4. Tips & Tricks

- **Always use `secure=True`** (or HTTPS) for Cloud. Plain HTTP to a Cloud endpoint fails.
- **Keep secrets in `.env`** and load them with `python-dotenv`; never hard-code passwords in scripts
  or docs — use `<password>` placeholders.
- **Use `clickhouse_connect` over `requests`** when you need typed results, compression, and
  bulk inserts; it handles the HTTPS/TLS handshake and protocol negotiation.
- **Region proximity reduces latency** — pick the region closest to your data producers/consumers.
- Cloud exposes a **`default` cluster** in `system.clusters`; use it for `Distributed`-style queries
  when you create them.
- **Idle services** may scale down; expect a brief wake-up on first query after idle.
- Use **`SHOW DATABASES`** / `system.tables` to confirm what already exists in your service.

## 5. Common Pitfalls (Exam Traps)

- **Trying plain HTTP `:8123` against Cloud.** Cloud requires TLS; the HTTPS port is **`8443`**.
- **Forgetting `--secure` / `secure=True`.** The connection then refuses or negotiates wrongly.
- **Committing `.env` with real credentials.** Always use placeholders in docs and keep secrets out
  of version control.
- **Assuming Cloud behaves differently from self-managed SQL.** The SQL/engines are the same; only
  operations (scaling, backups, ports) differ.
- **Confusing the HTTP user `default` with unrestricted admin.** Cloud restricts privileges; create
  scoped users for apps.
- **Hard-coding the host.** Treat `<host>` as configuration (from `.env`), not a constant.

## 6. Hands-on Lab

**Goal:** stand up connectivity to the repo's Cloud service exactly as the repo does.

**Step 1 — Create the `.env`** (if absent) with placeholders, and fill from your Cloud console:

```text
USER_NAME=default
PASSWORD=<password>
HOST=<host>
```

**Step 2 — Set up the Python venv** and install dependencies:

```bash
python3 -m venv path/to/venv
source path/to/venv/bin/activate
pip install clickhouse-connect python-dotenv
```

**Step 3 — Smoke test via curl** (repo file [`first_setup_connect.sh`](../../first_setup_connect.sh)):

```bash
curl --user 'default:<password>' --request POST --data-binary 'SELECT 1' https://<host>:8443
```

**Step 4 — Smoke test via Python** (repo file [`lab_clickhouse_connect.py`](../../lab_clickhouse_connect.py)):

```bash
python lab_clickhouse_connect.py
# Expected: Result: 1
```

**Step 5 — Inspect the Cloud service:**

```sql
SELECT version();
SELECT hostName(), currentDatabase();
SELECT cluster, shard_num, replica_num FROM system.clusters;
```

**Deliverable:** a note recording the Cloud region, the version, and the confirmed `8443`/TLS path.

## 7. Practice Exam Questions (with answers)

> Original, **exam-style** questions — not official exam content.

**Q1.** Which port and protocol does ClickHouse Cloud expose for the HTTP interface?

- A. `8123`, plain HTTP
- B. `8443`, HTTPS with TLS
- C. `9000`, native TCP
- D. `9440`, native TLS

**Answer: B.** Cloud serves HTTP over TLS on `8443`.

**Q2.** What argument to `clickhouse_connect.get_client()` enables TLS?

**Answer:** `secure=True`.

**Q3.** Where should the Cloud password be stored in this repo's setup?

**Answer:** In `.env` (loaded with `python-dotenv` via `load_dotenv()`), referenced as `PASSWORD`.
Docs use the placeholder `<password>`.

**Q4.** True or False: A ClickHouse Cloud "service" is a managed cluster, so sharding/replication are
handled for you.

**Answer: True.**

**Q5.** Which HTTP status behaviour would you expect if you attempted a plain HTTP request to the
Cloud HTTPS port?

**Answer:** The request fails / is rejected because the endpoint expects TLS; you must use
`https://` (port `8443`) and provide credentials.

## 8. References

- [ClickHouse Cloud onboarding](https://clickhouse.com/docs/en/cloud/get-started)
- [HTTP interface](https://clickhouse.com/docs/en/interfaces/http)
- [clickhouse-connect (Python)](https://clickhouse.com/docs/en/integrations/python)
- Repo: [`first_setup_connect.sh`](../../first_setup_connect.sh), [`lab_clickhouse_connect.py`](../../lab_clickhouse_connect.py), [`.env`](../../.env)
- Next: [Clients & Tools](03-clients-and-tools.md)
