# Hands-On Labs — ClickHouse Certified Developer

> 8 practical, end-to-end labs for the **ClickHouse Certified Developer** exam.
> Every lab runs against the **real ClickHouse Cloud** instance already configured in this repo
> (`https://<host>:8443`, HTTP user `default` from `.env`).

---

## 1. How to run the labs

All commands are executed from the **repository root** unless stated otherwise.

```bash
# 1. Go to the repo root
cd /Users/mtt/Documents/devops/clickhouse

# 2. Confirm credentials are present (HOST / USER_NAME / PASSWORD)
cat .env

# 3. Sanity-check connectivity (HTTP interface)
curl --user "default:<password>" --request POST --data-binary 'SELECT 1' https://<host>:8443

# 4. Python client sanity-check
./path/to/venv/bin/python lab_clickhouse_connect.py
```

- `<host>` and `<password>` come from `.env` (`HOST`, `PASSWORD`). **Never commit real credentials.**
- The Python client (`clickhouse_connect` 1.14.0) and `python-dotenv` are installed in `path/to/venv`.
- Optional extras used by some labs: `pip install pandas` (for `insert_df`), and the
  `clickhouse-client` / `clickhouse-local` binaries (documented, install-on-demand).

---

## 2. Lab index

| Lab | Goal | Exam domain | Difficulty |
| --- | --- | --- | --- |
| [01 — Setup & Connect](./01-setup-and-connect/README.md) | Verify HTTP + Python connectivity, create the `don_hang_lab` working database | Data ingestion; Operations & monitoring | Beginner |
| [02 — Create Table & Load CSV](./02-create-table-and-load-csv/README.md) | Build a `MergeTree` `orders` table, load `don_hang.csv` (HTTP + Python), verify counts/revenue | Data modeling & types; Data ingestion | Beginner |
| [03 — MergeTree Tuning](./03-merge-tree-tuning/README.md) | Design `ORDER BY` + `PARTITION BY`, inspect `system.parts`, `OPTIMIZE FINAL`, compare `query_log` | Storage internals & optimization; Table engines | Intermediate |
| [04 — Aggregation Queries](./04-aggregation-queries/README.md) | Revenue by city, top products, `GROUP BY ALL`, `WITH TOTALS`, `quantiles`, `countIf/sumIf` | Querying & functions | Beginner |
| [05 — Materialized Views](./05-materialized-views/README.md) | `SummingMergeTree` + `AggregatingMergeTree` targets fed by a `MATERIALIZED VIEW` | Table engines; Schema design (MV) | Advanced |
| [06 — Dictionaries](./06-dictionaries/README.md) | Build a `cities` lookup table + `DICTIONARY`, enrich queries with `dictGet` | Data management | Intermediate |
| [07 — TTL & Mutations](./07-ttl-and-mutations/README.md) | Table `TTL`, `ALTER … UPDATE/DELETE`, `system.mutations`, lightweight `DELETE`, partition ops | Data management | Intermediate |
| [08 — Performance Tuning](./08-performance-tuning/README.md) | `EXPLAIN`, `PREWHERE`, skip indexes, projections, measure `read_rows` before/after | Storage internals & optimization; Operations & monitoring | Advanced |

---

## 3. How the labs map to the exam blueprint

The ClickHouse Certified Developer exam is organised around the domains below. The labs are ordered
so that each one exercises one or more of them:

| Exam domain | Labs |
| --- | --- |
| 1. Data modeling & types | 02, 05 |
| 2. Table engines | 03, 05 |
| 3. Querying & functions | 04 |
| 4. Data ingestion | 01, 02 |
| 5. Storage internals & optimization | 03, 08 |
| 6. Data management | 06, 07 |
| 7. Operations & monitoring | 01, 08 |
| 8. Security & access control | (covered in `10-security-access-control`) |

**Suggested order:** run 01 → 02 first (they create the shared `don_hang_lab.orders` table). Labs
03–08 are self-contained and can be run in any order, but each assumes Lab 01 has created the
`don_hang_lab` database.

---

## 4. Conventions

- `don_hang_lab` is the **workspace database**; every lab creates and cleans up its **own** tables.
- Fenced blocks are tagged `sql`, `bash`, or `python`.
- Placeholders use `<angle-brackets>`; keep secrets in `.env`.
- Each lab ends with **Cleanup** (drop what it created) and **Challenge exercises** + **Solutions**.

---

## 5. Dataset (`don_hang.csv`)

| Column | ClickHouse type | Meaning |
| --- | --- | --- |
| `order_id` | `UInt32` | Order identifier |
| `order_time` | `DateTime` | Order timestamp (`2026-01-01` … `2026-02-11`) |
| `city` | `LowCardinality(String)` | `Ha Noi` / `Da Nang` / `TP HCM` |
| `product` | `LowCardinality(String)` | `Banh mi` / `Ca phe` / `Tra sua` / `Nuoc ep` |
| `quantity` | `UInt8` | Units ordered |
| `unit_price` | `UInt32` | Price per unit (VND) |

**2,000 data rows.** Reference totals used as expected output across labs:

- Total revenue `sum(quantity * unit_price)` = **220,140,000**
- By city: `TP HCM` 74,690,000 · `Ha Noi` 72,855,000 · `Da Nang` 72,595,000
- By product revenue: `Tra sua` 69,210,000 · `Nuoc ep` 59,200,000 · `Ca phe` 56,280,000 · `Banh mi` 35,450,000
