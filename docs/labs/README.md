# Hands-On Labs — ClickHouse Certified Developer

> These eight topic labs share a scratch database. For exam practice start with the [ten Cloud labs](../cloud/README.md).

---

## 1. How to run the labs

All commands are executed from the **repository root** unless stated otherwise.

```bash
# 1. Go to the repo root
cd "$(git rev-parse --show-toplevel)"

# 2. Confirm credentials are present (HOST / USER_NAME / PASSWORD)
cut -d= -f1 .env

# 3. With HOST and USER_NAME exported, enter the SQL password when prompted
curl --user "$USER_NAME" --data-binary 'SELECT 1' "https://$HOST:8443"

# 4. Python client sanity-check
./path/to/venv/bin/python lab_clickhouse_connect.py
```

- `<host>` and `<password>` come from `.env` (`HOST`, `PASSWORD`). **Never commit real credentials.**
- Create the virtual environment using the [root instructions](../../README.md).
- Optional extras used by some labs: `pip install pandas` (for `insert_df`), and the
  `clickhouse-client` / `clickhouse-local` binaries (documented, install-on-demand).

---

## 2. Lab index

| Lab | Goal | Study topic | Difficulty |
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

## 3. Supplementary topics

See the [official objective mapping](../exam/01-blueprint-and-domains.md) for exam scope.

| Study topic | Labs |
| --- | --- |
| 1. Data modeling & types | 02, 05 |
| 2. Table engines | 03, 05 |
| 3. Querying & functions | 04 |
| 4. Data ingestion | 01, 02 |
| 5. Storage internals & optimization | 03, 08 |
| 6. Data management | 06, 07 |
| 7. Operations & monitoring | 01, 08 |
| 8. Security & access control | (covered in `10-security-access-control`) |

Run 01 then 02 once. Keep the original 2,000 rows for 04 and 06. Lab 05 works on a copy.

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
