# ClickHouse Certified Developer — Study & Lab Workspace

A hands-on workspace for learning **ClickHouse** and preparing for the **ClickHouse Certified
Developer** exam.

**Lộ trình thực hành** · [Báo cáo rà soát](docs/audit.md) → [10 lab Cloud](docs/cloud/README.md) → [2 project và đồ án cuối](docs/projects/README.md) → [2 đề thi thử](docs/exam/mocks/README.md)

Xem [5 nhóm mục tiêu và quy định thi](docs/exam/01-blueprint-and-domains.md) trước khi bắt đầu. Bộ 60 câu hỏi cũ dùng để tự ôn lý thuyết.

## 1. What's in this repository

| Area          | Path                                                      | Description                                                                                                          |
| ------------- | --------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| Study guide   | [`docs/`](docs/README.md)                                | Complete knowledge base: orientation → engines → querying → ingestion → internals → ops → security → advanced |
| Labs          | [`docs/labs/`](docs/labs/README.md)                      | 8 runnable end-to-end labs (connect, load CSV, tuning, MVs, dictionaries, TTL, perf)                                 |
| Exam prep     | [`docs/exam/`](docs/exam/README.md)                      | Blueprint, 14-day / 7-day study plan, cheatsheet, per-domain practice questions                                      |
| Resources     | [`docs/resources/`](docs/resources/README.md)            | Glossary and reference links                                                                                         |
| Lessons       | [`lessons/`](lessons/)                                   | Step-by-step fundamentals lessons (bilingual, Vietnamese-friendly)                                                   |
| Local server  | [`docker-compose.yaml`](docker-compose.yaml)             | ClickHouse server (Docker) with backups + Prometheus metrics                                                         |
| Server config | [`config/lab.xml`](config/lab.xml)                       | Enables local backup disk and Prometheus metrics endpoint                                                            |
| Client script | [`lab_clickhouse_connect.py`](lab_clickhouse_connect.py) | Minimal `clickhouse_connect` smoke test against ClickHouse Cloud                                                   |
| SQL snippets  | [`SQL/`](SQL/)                                           | Sample queries against the dataset                                                                                   |
| Sample data   | [`don_hang.csv`](don_hang.csv)                           | 2,000-row Vietnamese F&B orders dataset (used by all labs)                                                           |
| Roadmap       | [`images/0-roadmap.png`](images/0-roadmap.png)           | Visual learning roadmap                                                                                              |

---

## 2. Documentation map

```
docs/
├── 00-orientation/               ← what ClickHouse is, architecture, OLAP vs OLTP
├── 01-getting-started/           ← install, Cloud, clients, first queries
├── 02-data-types/                ← numeric, string, date/time, composite, special
├── 03-table-engines/             ← MergeTree family, Log family, special engines
├── 04-schema-design/             ← ORDER BY / PK, partitions, skip indexes, projections, codecs, MVs
├── 05-querying/                  ← SELECT, aggregations, joins, window fns, arrays, HOFs, optimization
├── 06-data-ingestion/            ← INSERT, formats, bulk load, Kafka/streaming, clickhouse_connect
├── 07-data-management/           ← mutations, deletes, TTL, dictionaries, backups
├── 08-internals-and-optimization/← parts/merges, marks/granules, pipeline, profiling, settings
├── 09-monitoring-and-operations/ ← system tables, query_log, metrics, troubleshooting
├── 10-security-access-control/   ← users, roles, RBAC, row/column policies, quotas
├── 11-advanced-topics/           ← replication, sharding, Distributed, integrations
├── cloud/                        ← native client practice
├── projects/                     ← sales, latency and reconciliation
├── labs/                         ← 8 hands-on labs
├── exam/                         ← blueprint, study plan, cheatsheet, practice questions
└── resources/                    ← glossary, references
```

Start at the [documentation index](docs/README.md), or jump straight to the
[exam study plan](docs/exam/02-study-plan.md).

---

## 3. Prerequisites

- **Docker** + Docker Compose (for the local server), **or** a ClickHouse Cloud account.
- **Python 3.12+** with `clickhouse_connect` and `python-dotenv`. Run `python3 -m venv path/to/venv` and `./path/to/venv/bin/python -m pip install -r requirements.txt` for Python examples.
- Optional: `curl`, `clickhouse-client`, `clickhouse-local`, `pandas` (for `insert_df`).
- ≥ 8 GB RAM and ≥ 20 GB free disk for the local Docker setup.

---

## 4. Quickstart

### Option A — Local ClickHouse via Docker

```bash
# Set the server password in .env (CLICKHOUSE_PASSWORD=...), then:
docker compose up -d
docker compose ps

# Open the SQL console over the native protocol
docker exec -it clickhouser clickhouse-client --ask-password -q "SELECT version()"

# Or use the browser play UI:  http://localhost:8123/play
```

Exposed ports:

| Port      | Purpose                                               |
| --------- | ----------------------------------------------------- |
| `8123`  | HTTP interface (curl, browser, most client libraries) |
| `19000` | Native protocol (mapped from container `9000`)      |
| `9363`  | Prometheus metrics                                    |

### Option B — ClickHouse Cloud

```bash
# HTTP check using exported HOST and USER_NAME. Enter the SQL password when prompted.
curl --user "$USER_NAME" --request POST --data-binary 'SELECT 1' "https://$HOST:8443"

# Python client smoke test
./path/to/venv/bin/python lab_clickhouse_connect.py
```

---

## 5. Configuration

Environment variables are read from a local `.env` file:

| Variable                                 | Used by              | Meaning                                        |
| ---------------------------------------- | -------------------- | ---------------------------------------------- |
| `HOST`                                 | Python client / curl | ClickHouse Cloud endpoint host                 |
| `USER_NAME`                            | Python client / curl | HTTP user                                      |
| `PASSWORD`                             | Python client / curl | HTTP password                                  |
| `CLICKHOUSE_PASSWORD`                  | docker-compose       | Local server password                          |
| `CLICKHOUSE_DEFAULT_ACCESS_MANAGEMENT` | docker-compose       | Enables SQL-driven access control (`1` = on) |

> ⚠️ **Never commit real credentials.** This repo's `.env` and any `*clickhouse-api-key*` files
> contain secrets — keep them local and use `<host>` / `<password>` placeholders in docs.

---

## 6. Sample dataset — `don_hang.csv`

2,000 rows of Vietnamese F&B orders. Schema and reference totals:

| Column         | ClickHouse type            | Meaning                              |
| -------------- | -------------------------- | ------------------------------------ |
| `order_id`   | `UInt32`                 | Order identifier                     |
| `order_time` | `DateTime`               | Order timestamp                      |
| `city`       | `LowCardinality(String)` | Ha Noi / Da Nang / TP HCM            |
| `product`    | `LowCardinality(String)` | Banh mi / Ca phe / Tra sua / Nuoc ep |
| `quantity`   | `UInt8`                  | Units ordered                        |
| `unit_price` | `UInt32`                 | Price per unit (VND)                 |

Reference totals: total revenue `220,140,000` VND · top city `TP HCM` 74,690,000 ·
top product `Tra sua` 69,210,000.

---

## 7. Learning path

1. [`docs/00-orientation/`](docs/00-orientation/) → [`docs/01-getting-started/`](docs/01-getting-started/)
2. [`docs/02-data-types/`](docs/02-data-types/) → [`docs/03-table-engines/`](docs/03-table-engines/) → [`docs/04-schema-design/`](docs/04-schema-design/)
3. [`docs/05-querying/`](docs/05-querying/) → [`docs/06-data-ingestion/`](docs/06-data-ingestion/)
4. [`docs/07-data-management/`](docs/07-data-management/) → [`docs/08-internals-and-optimization/`](docs/08-internals-and-optimization/)
5. [`docs/09-monitoring-and-operations/`](docs/09-monitoring-and-operations/) → [`docs/10-security-access-control/`](docs/10-security-access-control/)
6. [`docs/11-advanced-topics/`](docs/11-advanced-topics/) (awareness level)
7. [`docs/labs/`](docs/labs/README.md) (all 8) → [`docs/exam/practice-questions/`](docs/exam/practice-questions/) → [`docs/exam/02-study-plan.md`](docs/exam/02-study-plan.md)

---

## 8. Cleanup

```bash
docker compose down       # stop the lab, keep data
docker compose down -v    # stop and delete the volume (wipes all local data)
```
