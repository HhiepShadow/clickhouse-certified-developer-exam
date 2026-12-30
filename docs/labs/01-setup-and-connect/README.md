# Lab 01 — Setup & Connect

> Exam domains: Data ingestion; Operations & monitoring | Difficulty: Beginner | Estimated time: 20 min

## 1. Goal

Establish a working connection to the **ClickHouse Cloud** instance using both interfaces you will use all
course:

1. the **HTTP interface** with `curl` (the lowest-level, dependency-free path), and
2. the **native Python client** `clickhouse_connect`.

Then create the shared workspace database `don_hang_lab`, inspect the engine with `currentDatabase()` and
`version()`, and list the databases.

## 2. Prerequisites

- Repo checked out at `/Users/mtt/Documents/devops/clickhouse`.
- `.env` present with `HOST`, `USER_NAME`, `PASSWORD`.
- `clickhouse_connect` and `python-dotenv` installed in `path/to/venv`.
- `curl` available on the shell (`curl --version`).

## 3. Environment setup

```bash
cd /Users/mtt/Documents/devops/clickhouse

# Show credentials (do NOT copy the real values into shared docs)
cat .env
```

Load them into shell variables for the curl examples:

```bash
export HOST=$(grep '^HOST=' .env | cut -d= -f2-)
export USER_NAME=$(grep '^USER_NAME=' .env | cut -d= -f2-)
export PASSWORD=$(grep '^PASSWORD=' .env | cut -d= -f2-)
echo "host=$HOST user=$USER_NAME"
```

> The endpoint is **HTTPS on port 8443**. The HTTP user is `default`. In docs always write
> `<host>` / `<password>`; keep the real values only in `.env`.

## 4. Step-by-step instructions

### Step 1 — Verify connectivity with curl

This is exactly the command in `first_setup_connect.sh`:

```bash
curl --user "default:${PASSWORD}" \
    --request POST \
    --data-binary 'SELECT 1' \
    "https://${HOST}:8443"
```

Expected response (plain text):

```text
1
```

### Step 2 — Ask the server who it is

The HTTP interface always answers with the result of the query in the request body.

```bash
curl --user "default:${PASSWORD}" \
    --request POST \
    --data-binary 'SELECT currentDatabase(), version(), hostName()' \
    "https://${HOST}:8443"
```

### Step 3 — Verify connectivity with the Python client

The repo already ships a minimal example, `lab_clickhouse_connect.py`, which loads `.env` with
`python-dotenv` and opens a client with `secure=True` (HTTPS):

```bash
./path/to/venv/bin/python lab_clickhouse_connect.py
# Result:  1
```

Create an equivalent inline script (`lab01_connect.py`) that also prints server metadata. Note the
function-level comments and the use of `try/finally` to always close the client:

```python
import os
from dotenv import load_dotenv
import clickhouse_connect


def get_client():
    """Build a secure (HTTPS) clickhouse_connect client from .env credentials."""
    load_dotenv()
    return clickhouse_connect.get_client(
        host=os.getenv("HOST"),
        user=os.getenv("USER_NAME"),
        password=os.getenv("PASSWORD"),
        secure=True,            # ClickHouse Cloud requires TLS on port 8443
    )


def main():
    """Connect and print the result of SELECT 1 plus server metadata."""
    client = get_client()
    try:
        print("SELECT 1 ->", client.query("SELECT 1").result_set[0][0])

        # One round-trip, three scalar columns
        row = client.query(
            "SELECT currentDatabase(), version(), hostName()"
        ).result_set[0]
        print("database:", row[0])
        print("version :", row[1])
        print("hostname:", row[2])
    finally:
        client.close()


if __name__ == "__main__":
    main()
```

Run it:

```bash
./path/to/venv/bin/python lab01_connect.py
```

### Step 4 — Create the workspace database

Create the shared database used by every subsequent lab. `IF NOT EXISTS` makes the step idempotent.

```sql
CREATE DATABASE IF NOT EXISTS don_hang_lab;
```

Run it from curl:

```bash
curl --user "default:${PASSWORD}" \
    --data-binary 'CREATE DATABASE IF NOT EXISTS don_hang_lab' \
    "https://${HOST}:8443"
```

### Step 5 — List databases

```sql
SHOW DATABASES;
```

Or via the Python client (shows how to iterate rows):

```python
import os
from dotenv import load_dotenv
import clickhouse_connect

load_dotenv()
client = clickhouse_connect.get_client(
    host=os.getenv("HOST"),
    user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"),
    secure=True,
)

result = client.query("SHOW DATABASES")
for (name,) in result.result_rows:      # result_rows = list[tuple]
    print(name)

client.close()
```

`don_hang_lab` must appear in the output.

## 5. Expected output

```
$ ./path/to/venv/bin/python lab01_connect.py
SELECT 1 -> 1
database: default
version : 24.x.x.x
hostname: <cloud-node>
```

`SHOW DATABASES` includes at least: `system`, `information_schema`, `INFORMATION_SCHEMA`, `default`,
and the new `don_hang_lab`.

## 6. Verification

```sql
-- 1. The database exists
SELECT count() FROM system.databases WHERE name = 'don_hang_lab';   -- 1

-- 2. We are speaking to the expected server
SELECT currentDatabase(), hostName();
```

- curl returns `1` for `SELECT 1`.
- Python returns the same value and non-empty `version()` / `hostName()`.
- `system.databases` reports one row for `don_hang_lab`.

## 7. Cleanup

This lab only **creates** the shared workspace database, so do **not** drop it — later labs depend on it.
If you need a truly clean slate:

```sql
DROP DATABASE IF EXISTS don_hang_lab;
```

Then re-create it by re-running Step 4.

```bash
# Remove the throwaway inline script (optional)
rm -f lab01_connect.py
```

## 8. Challenge exercises

1. Over HTTPS, change the `SELECT 1` query to `SELECT * FROM system.numbers LIMIT 5` and format the
   response as JSON using the HTTP interface (hint: append `FORMAT JSON` to the query).
2. Use the Python client to print the result **column names** in addition to the values (inspect the
   `QueryResult` object returned by `client.query`).
3. Disable TLS by calling `get_client(..., secure=False)` and observe the error. Explain why it fails.

## 9. Solutions

```bash
# 1. JSON formatting over HTTP
curl --user "default:${PASSWORD}" \
     --data-binary 'SELECT * FROM system.numbers LIMIT 5 FORMAT JSON' \
     "https://${HOST}:8443"
```

```python
# 2. Column names come from the QueryResult attributes
result = client.query("SELECT currentDatabase(), version()")
print("columns:", result.column_names)     # ['currentDatabase()', 'version()']
print("rows   :", result.result_rows)
```

```text
# 3. secure=False negotiates a plain-HTTP handshake on port 8443.
#    The Cloud endpoint only accepts TLS, so the connection is refused /
#    the handshake fails. Cloud is HTTPS-only on 8443.
```
