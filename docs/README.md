# ClickHouse Certified Developer — Complete Study & Lab Guide

> A single, self-contained knowledge base covering **every concept, tool, technique, tip & trick, hands-on lab,
> and exam-style question** needed to pass the **ClickHouse Certified Developer** exam — and to build
> production-grade ClickHouse systems.

---

## 0. Who this is for

- Engineers preparing for the **ClickHouse Certified Developer** exam.
- Data analysts / data engineers moving from row-oriented SQL (MySQL/Postgres/MSSQL) to **column-oriented OLAP**.
- Backend developers integrating ClickHouse (Python `clickhouse_connect`, HTTP, JDBC, Kafka...).

---

## 1. Lab environment (this repo)

All labs in `docs/labs/` are written to run against **your own environment**, which already exists in this repo:

| Piece | Value |
| --- | --- |
| Service | ClickHouse Cloud (AWS `ap-southeast-1`) |
| Endpoint | `https://<your-host>:8443` |
| HTTP user | `default` (see `.env`) |
| Python client | `clickhouse_connect` (installed in `path/to/venv`) |
| Sample data | [`don_hang.csv`](../don_hang.csv) — Vietnamese F&B orders |

`don_hang.csv` schema (used by most labs):

| Column | Suggested ClickHouse type | Meaning |
| --- | --- | --- |
| `order_id` | `UInt32` | Order identifier |
| `order_time` | `DateTime` | Order timestamp |
| `city` | `LowCardinality(String)` | Ha Noi / Da Nang / TP HCM |
| `product` | `LowCardinality(String)` | Banh mi / Ca phe / Tra sua / ... |
| `quantity` | `UInt8` | Units ordered |
| `unit_price` | `UInt32` | Price per unit (VND) |

> Never commit real credentials. Use `<host>`, `<password>` placeholders in docs and keep secrets in `.env`.

---

## 2. How this documentation is organized

```
docs/
├── README.md                     ← you are here (index, learning path, map)
├── 00-orientation/               ← what ClickHouse is, architecture, OLAP vs OLTP
├── 01-getting-started/           ← install, Cloud, clients, first queries
├── 02-data-types/                ← numeric, string, date/time, composite, special
├── 03-table-engines/             ← MergeTree family, Log family, special engines
│   ├── 01-merge-tree-family/
│   ├── 02-log-family/
│   ├── 03-special-engines/
│   └── 04-choosing-an-engine.md
├── 04-schema-design/             ← ORDER BY / PK, partitions, skip indexes, projections, codecs, MVs
├── 05-querying/                  ← SELECT, aggregations, joins, window fns, arrays, HOFs, optimization
├── 06-data-ingestion/            ← INSERT, formats, bulk load, Kafka/streaming, clickhouse_connect
├── 07-data-management/           ← mutations, deletes, TTL, dictionaries, backups
├── 08-internals-and-optimization/← parts/merges, marks/granules, pipeline, profiling, settings
├── 09-monitoring-and-operations/ ← system tables, query_log, metrics, troubleshooting
├── 10-security-access-control/   ← users, roles, RBAC, row/column policies, quotas
├── 11-advanced-topics/           ← replication, sharding, Distributed, integrations
├── labs/                         ← 8 end-to-end hands-on labs (runnable)
├── exam/                         ← blueprint, study plan, cheatsheet, practice questions (by domain)
└── resources/                    ← glossary, references, useful datasets
```

---

## 3. Recommended learning path

**Track A — Fast pass for the exam** (follow in order):

1. `00-orientation` → `01-getting-started` (foundations + environment)
2. `02-data-types` → `03-table-engines` → `04-schema-design` (**highest exam weight**)
3. `05-querying` → `06-data-ingestion`
4. `07-data-management` → `08-internals-and-optimization`
5. `09-monitoring-and-operations` → `10-security-access-control`
6. `11-advanced-topics` (awareness level)
7. `labs/` (do all 8) → `exam/practice-questions/` (drill per domain) → `exam/02-study-plan.md`

**Track B — Just-in-time lookup**: jump straight to a topic file via the folder map above.

---

## 4. Exam overview

The **ClickHouse Certified Developer** exam validates practical, production-focused ClickHouse skills. Use the
map below to connect exam domains to this documentation.

> ⚠️ Verify the exact current format (question count, duration, passing score, delivery platform) on the official
> **ClickHouse Academy** page before booking. Details change; the *knowledge domains* below are stable.

| Exam domain | What it tests | Docs |
| --- | --- | --- |
| **1. Data modeling & types** | Choosing types, `Nullable`, `LowCardinality`, coercion rules, schema design | `02-data-types`, `04-schema-design` |
| **2. Table engines** | MergeTree family semantics (Replacing/Summing/Aggregating/Collapsing), when to use which | `03-table-engines` |
| **3. Querying & functions** | Aggregations, joins, window functions, arrays/maps, higher-order functions | `05-querying` |
| **4. Data ingestion** | INSERT, input formats, bulk file load, streaming/Kafka, client libraries | `06-data-ingestion` |
| **5. Storage internals & optimization** | Parts/merges, marks/granules, `ORDER BY`/`PARTITION BY`, skip indexes, projections, codecs | `04-schema-design`, `08-internals-and-optimization` |
| **6. Data management** | Mutations, lightweight deletes, TTL, dictionaries, partition operations | `07-data-management` |
| **7. Operations & monitoring** | `system.*` tables, `query_log`, metrics, troubleshooting | `09-monitoring-and-operations` |
| **8. Security & access control** | Users, roles, RBAC, row/column policies, quotas | `10-security-access-control` |

See [`exam/01-blueprint-and-domains.md`](exam/01-blueprint-and-domains.md) for the detailed breakdown and
[`exam/02-study-plan.md`](exam/02-study-plan.md) for a staged study plan.

### About the practice questions

The questions in [`exam/practice-questions/`](exam/practice-questions/) are **original, exam-style questions**
written against each domain — they are **not leaked or official exam content** (no such material is public or
permitted). They are calibrated to the same topics, difficulty, and reasoning style you should expect, each with
a full answer explanation.

---

## 5. Conventions used across these docs

- **Every topic file** follows the same skeleton:
  `Concept → Syntax → Examples → Tips & Tricks → Common Pitfalls (Exam Traps) → Hands-on Lab → Practice Questions → References`.
- SQL is runnable as-is where possible; placeholders use `<angle-brackets>`.
- Examples prefer the repo's `don_hang` dataset and ClickHouse built-ins (`numbers()`, `system.numbers`, `generateRandom`).
- "Exam Trap" callouts mark the exact reasoning mistakes that cost marks.

---

## 6. Quick reference links

- [My ClickHouse 4-page SQL cheatsheet](exam/03-cheatsheet.md)
- [Glossary of ClickHouse terms](resources/glossary.md)
- [Lab index](labs/README.md)
- [Practice questions index](exam/practice-questions/README.md)
