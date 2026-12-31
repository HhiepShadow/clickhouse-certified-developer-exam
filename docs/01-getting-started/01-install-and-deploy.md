# Install & Deploy

> Module: 01-getting-started | Difficulty: Beginner | Study priority: Medium

## 1. Concept

ClickHouse can be installed and run in several ways. The exam expects you to recognize each option
and know *when* to use it.

- **Docker image `clickhouse/clickhouse-server`.** The fastest way to get a local server. One
  `docker run` gives you a full server; mount volumes for data/config persistence.
- **DEB / RPM packages.** Native system packages for Linux (`apt`/`yum`). Suitable for
  production single nodes and building blocks of a cluster. Install the `clickhouse-server` and
  `clickhouse-client` packages.
- **Single static binary.** A self-contained `clickhouse` executable that behaves as a multi-tool:
  run `clickhouse server`, `clickhouse client`, or `clickhouse local` from the *same* binary. Great
  for environments without a package manager.
- **`clickhouse-local`.** A powerful, serverless mode: run the full ClickHouse SQL engine directly
  against local files (CSV, Parquet, JSON, ...) with **no server**. Ideal for ad-hoc analysis,
  conversions, and ETL prototyping. Equivalent to running `clickhouse local`.
- **ClickHouse Cloud.** Managed service — no installation at all. Covered in
  [02 — ClickHouse Cloud](02-clickhouse-cloud.md).

Default ports to remember:

| Port | Purpose |
| --- | --- |
| `9000` | Native TCP protocol (used by `clickhouse-client`) |
| `8123` | HTTP interface (plain) |
| `8443` | HTTPS interface (TLS) — used by ClickHouse Cloud |
| `9440` | Native protocol with TLS |

## 2. Syntax & Key APIs

**Docker** — run a local server with the `clickhouse/clickhouse-server` image:

```bash
docker run -d --name clickhouse-server \
  -p 9000:9000 -p 8123:8123 \
  -v "$PWD/ch-data:/var/lib/clickhouse" \
  clickhouse/clickhouse-server:latest
```

Connect to it:

```bash
docker exec -it clickhouse-server clickhouse-client
```

**DEB/RPM** — install via the official repositories (Linux):

```bash
# Debian/Ubuntu (conceptual)
sudo apt-get install -y clickhouse-server clickhouse-client
sudo systemctl start clickhouse-server
```

```bash
# RHEL/CentOS (conceptual)
sudo yum install -y clickhouse-server clickhouse-client
```

**Single static binary** — download and run without a package manager:

```bash
curl https://clickhouse.com/ | sh          # downloads the `clickhouse` binary
./clickhouse server                        # start a server
./clickhouse client                        # connect with the bundled client
```

**`clickhouse-local`** — query files directly, no server:

```bash
clickhouse local -q "SELECT count() FROM file('don_hang.csv')"
```

## 3. Worked Examples

**Example 1 — Query a CSV with `clickhouse-local`** without any server (schema auto-inferred):

```bash
clickhouse local -q "SELECT city, count() FROM file('don_hang.csv') GROUP BY city"
```

**Example 2 — Convert CSV to Parquet locally:**

```bash
clickhouse local -q \
  "SELECT * FROM file('don_hang.csv') INTO OUTFILE 'don_hang.parquet' FORMAT Parquet"
```

**Example 3 — Verify a running server** (native client / HTTP):

```bash
clickhouse-client -q "SELECT version()"
curl 'http://localhost:8123/?query=SELECT%201'
```

**Example 4 — `clickhouse local` with an explicit schema** (mirrors `don_hang` typing):

```bash
clickhouse local -q "
SELECT city, sum(quantity * unit_price) AS revenue
FROM file('don_hang.csv', CSVWithNames,
  'order_id UInt32, order_time DateTime, city LowCardinality(String),
   product LowCardinality(String), quantity UInt8, unit_price UInt32')
GROUP BY city
ORDER BY revenue DESC"
```

## 4. Tips & Tricks

- Use **Docker for quick local testing**, the **static binary** when you cannot install packages, and
  **`clickhouse-local`** for one-off file analysis and format conversion.
- Persist Docker data with a bind mount (`-v`) so restarts do not lose data.
- `clickhouse-local` runs the **same engine** as the server, so behavior matches production SQL.
- For local Docker, connect over the **native port 9000**; for a remote HTTPS endpoint, use **8443**.
- Keep a `default` user for local dev, but never ship it to production — create named users and roles
  (see [Module 10](../10-security-access-control/README.md)).
- Pin image tags (e.g. `:24.x`) instead of `:latest` for reproducibility.

## 5. Common Pitfalls (Exam Traps)

- **Confusing ports.** Native `9000`/`9440` vs HTTP `8123`/`8443`. Cloud uses **HTTPS 8443**.
- **Thinking `clickhouse-local` needs a server.** It does not — it is serverless and self-contained.
- **Assuming the static binary is server-only.** It is a multi-tool: `server`, `client`, and `local`
  subcommands.
- **Expecting `docker run` to persist data by default.** Without a volume, data is lost when the
  container is removed.
- **Using the plain HTTP port against Cloud.** Cloud requires TLS; use `8443`/`https://`.
- **Mixing up "install package" vs "install binary".** Both are valid; the question is environment
  constraints (package manager availability).

## 6. Hands-on Lab

**Goal:** explore installed options locally, then confirm the repo's Cloud endpoint is reachable.

**Step 1 — Run a local server via Docker (optional but recommended):**

```bash
docker run -d --name ch-lab -p 9000:9000 -p 8123:8123 clickhouse/clickhouse-server:latest
docker exec -it ch-lab clickhouse-client -q "SELECT 1"
```

**Step 2 — Try `clickhouse-local` against the repo CSV** (no server needed):

```bash
clickhouse local -q "SELECT city, count() AS orders FROM file('don_hang.csv') GROUP BY city ORDER BY orders DESC"
```

**Step 3 — Confirm the repo's Cloud endpoint** (from
[`first_setup_connect.sh`](../../first_setup_connect.sh)):

```bash
curl --user 'default:<password>' \
     --request POST \
     --data-binary 'SELECT 1' \
     https://<host>:8443
```

**Step 4 — Note the differences** you observed: local ports `9000/8123`, Cloud `8443` + TLS, and
`clickhouse-local` needing no server at all.

**Deliverable:** a short table comparing (a) Docker local, (b) `clickhouse-local`, (c) Cloud, on
"needs install?", "needs server?", "port/protocol".

## 7. Practice Exam Questions (with answers)

> Original, **exam-style** questions — not official exam content.

**Q1.** Which tool lets you run ClickHouse SQL against a local Parquet file **without running a
server**?

- A. `clickhouse-client`
- B. `clickhouse-local`
- C. `clickhouse-server`
- D. `CLICKHOUSE` ODBC driver

**Answer: B.** `clickhouse-local` is the serverless engine for local files.

**Q2.** What is the Docker image name for the ClickHouse server?

**Answer:** `clickhouse/clickhouse-server`.

**Q3.** Which port does ClickHouse Cloud expose for HTTP with TLS?

**Answer:** `8443` (HTTPS), as opposed to `8123` for plain HTTP.

**Q4.** True or False: the static `clickhouse` binary can act as server, client, and local runner.

**Answer: True** (`clickhouse server`, `clickhouse client`, `clickhouse local`).

**Q5.** You must analyze a CSV on a machine with no Docker and no package manager. Which two options
are viable?

**Answer:** The **single static binary** (with `clickhouse local`) and **`clickhouse-local`** run
directly from that binary — no package manager or server required.

## 8. References

- [Install ClickHouse](https://clickhouse.com/docs/en/install)
- [clickhouse-local (tools)](https://clickhouse.com/docs/en/operations/utilities/clickhouse-local)
- [Docker image](https://hub.docker.com/r/clickhouse/clickhouse-server)
- [Ports & interfaces](https://clickhouse.com/docs/en/guides/sre/network-ports)
- Next: [ClickHouse Cloud](02-clickhouse-cloud.md)
