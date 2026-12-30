# Module 01 — Getting Started

## Overview

This module takes you from "nothing installed" to "running real queries against a ClickHouse
service". It covers the full onboarding surface a developer or exam candidate must know: the
**installation options** (Docker, DEB/RPM packages, the single static binary, and `clickhouse-local`),
**ClickHouse Cloud** provisioning and connection details (HTTPS on port **8443** with TLS),
the **clients and tools** you will use daily (`clickhouse-client`, the HTTP interface, Play UI,
JDBC/ODBC, `clickhouse_connect`, DBeaver/DataGrip), and the **first queries** that establish a working
loop: connect → create → insert → select → format.

Crucially, this module is grounded in **this repository's real environment**: a ClickHouse Cloud
service reachable over HTTPS, a `curl` example in [`first_setup_connect.sh`](../../first_setup_connect.sh),
a Python client script [`lab_clickhouse_connect.py`](../../lab_clickhouse_connect.py) driven by `.env`,
and the sample dataset [`don_hang.csv`](../../don_hang.csv) queried by
[`SQL/1-first_query.sql`](../../SQL/1-first_query.sql).

## Learning objectives

By the end of this module you will be able to:

- Choose between **installation options**: Docker image `clickhouse/clickhouse-server`, native
  DEB/RPM packages, a **single static binary**, and **`clickhouse-local`** for querying files with no
  server.
- Create and connect to a **ClickHouse Cloud** service, understanding the connection string,
  the **HTTPS 8443** endpoint, and **TLS** requirements.
- Use the main **clients and tools**: `clickhouse-client`, the HTTP interface, Play UI, JDBC/ODBC,
  Python `clickhouse_connect`, and GUI tools (DBeaver/DataGrip).
- Run **first queries**: `SELECT 1`, `CREATE DATABASE`/`CREATE TABLE` (MergeTree), `INSERT`,
  `SELECT`, `SHOW`/`DESCRIBE`, and control output with `FORMAT`.
- Reproduce the repo's setup end-to-end using `first_setup_connect.sh`, `.env` +
  `lab_clickhouse_connect.py`, and `SQL/1-first_query.sql`.

## Topics

| # | Topic | Description |
| --- | --- | --- |
| 01 | [Install & Deploy](01-install-and-deploy.md) | Docker, DEB/RPM packages, static binary, `clickhouse-local`; running a local server. |
| 02 | [ClickHouse Cloud](02-clickhouse-cloud.md) | Service creation, connection string, HTTPS 8443 + TLS, credentials, `.env` and the repo's setup. |
| 03 | [Clients & Tools](03-clients-and-tools.md) | `clickhouse-client`, HTTP interface, Play UI, JDBC/ODBC, `clickhouse_connect`, GUI tools. |
| 04 | [First Queries](04-first-queries.md) | `SELECT 1`, DDL, `INSERT`, `SELECT`, `SHOW`/`DESCRIBE`, `FORMAT`; running the repo's first query. |

## Hands-on labs

Every topic in this module has a lab that runs against the **repo's ClickHouse Cloud service**.
The shared environment:

| Piece | Value |
| --- | --- |
| Service | ClickHouse Cloud (AWS `ap-southeast-1`) |
| Endpoint | `https://<host>:8443` (TLS, HTTP) |
| HTTP user | `default` (see `.env`) |
| Python client | `clickhouse_connect` |
| Sample data | [`don_hang.csv`](../../don_hang.csv) |

Quick connectivity check used throughout (from [`first_setup_connect.sh`](../../first_setup_connect.sh)):

```bash
curl --user 'default:<password>' \
     --request POST \
     --data-binary 'SELECT 1' \
     https://<host>:8443
```

## Exam checklist

- [ ] I can state the four install options: **Docker, DEB/RPM packages, static binary, `clickhouse-local`**.
- [ ] I know the Docker image name `clickhouse/clickhouse-server` and default ports
      (**9000** native, **8123** HTTP, **8443** HTTPS).
- [ ] I can describe ClickHouse Cloud onboarding and why the endpoint is **HTTPS on 8443 with TLS**.
- [ ] I can connect with `clickhouse-client`, `curl` (HTTP), and Python `clickhouse_connect`.
- [ ] I know `secure=True` is required for `clickhouse_connect` against an HTTPS endpoint.
- [ ] I can write the minimal `CREATE TABLE ... ENGINE = MergeTree ORDER BY ...` and `INSERT`.
- [ ] I can use `SHOW`/`DESCRIBE`/`system.*` and control output with `FORMAT`.
- [ ] I can explain `clickhouse-local` versus a running server.

## References

- [Install ClickHouse](https://clickhouse.com/docs/en/install)
- [ClickHouse Cloud](https://clickhouse.com/docs/en/cloud)
- [clickhouse-client](https://clickhouse.com/docs/en/interfaces/cli)
- [HTTP interface](https://clickhouse.com/docs/en/interfaces/http)
- [clickhouse-connect (Python)](https://clickhouse.com/docs/en/integrations/python)
- Previous module: [00 — Orientation](../00-orientation/README.md)
