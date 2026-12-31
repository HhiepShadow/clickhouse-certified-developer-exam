# Module 06 — Data Ingestion

## Overview

Data ingestion is how rows get **into** ClickHouse. Because ClickHouse is a column-oriented OLAP
database, ingestion is optimized for **large, batched, append-only** writes. The exam (domain
*"Data ingestion"*) tests the ingestion **mechanisms** — `INSERT` variants, input formats, bulk
file loading, streaming (Kafka) and client libraries — and, just as important, the **performance
rules** that make writes fast or slow (batching, parts, async inserts).

The central mental model to carry through this module:

> A flush of new rows creates one or more **parts** on disk in a MergeTree table. Ingestion is a
> trade-off between write amplification (too many small parts) and latency (waiting to batch).

## Learning objectives

After this module you can:

- Write data with `INSERT INTO ... VALUES`, `INSERT ... SELECT`, `INSERT INTO ... FORMAT`, and
  `INSERT INTO t SELECT ... FROM input(...) FORMAT ...`.
- Configure **async inserts** (`async_insert`, `wait_for_async_insert`) and **deduplication**
  (`insert_deduplicate`, `insert_deduplication_token`).
- Explain **insert-time column behavior** for `DEFAULT`, `EPHEMERAL`, `ALIAS`, and `MATERIALIZED`
  columns.
- Choose the right **input format** (CSV, TSV, JSON*, Values, Native, Parquet, ORC, Avro) for a given
  source.
- Bulk-load `don_hang.csv` via `clickhouse-client`, HTTP `curl`, Python `clickhouse_connect`, and
  convert locally with `clickhouse-local`.
- Build a **Kafka → MergeTree** pipeline using the Kafka table engine plus a materialized view.
- Use the Python **`clickhouse_connect`** client (`query`, `query_df`, `insert`, `insert_df`,
  `command`, async client) against this repo's Cloud instance.

## Topics

| # | File | Focus | Study priority |
| --- | --- | --- | --- |
| 1 | [01-insert-statements.md](01-insert-statements.md) | `INSERT` syntax, async inserts, dedup, column semantics | High |
| 2 | [02-input-formats.md](02-input-formats.md) | Formats, the `FORMAT` clause, schema in format | High |
| 3 | [03-bulk-loading-files.md](03-bulk-loading-files.md) | Bulk loading, batching, parts, `clickhouse-local` | High |
| 4 | [04-streaming-and-kafka.md](04-streaming-and-kafka.md) | Kafka engine, MV pattern, delivery semantics | Medium |
| 5 | [05-clickhouse-connect-python.md](05-clickhouse-connect-python.md) | Runtime walkthrough with `clickhouse_connect` | High |

## Hands-on labs

Each topic file ends with a runnable lab. Collectively they take you from a CSV on disk to a
queryable `don_hang` table and a Python ingestion job:

1. **Syntax lab** — `INSERT ... VALUES`, `INSERT ... SELECT`, `INSERT ... FORMAT`, then verify with
   `SELECT count()`.
2. **Format lab** — load the same file as CSV, TSV, and JSONEachRow; compare `Native` vs `JSONEachRow`.
3. **Bulk lab** — load `don_hang.csv` with `clickhouse-client`, `curl`, and `clickhouse_connect`;
   inspect part counts in `system.parts`.
4. **Streaming lab** — create a Kafka engine table + MV (requires a broker) or simulate with the HTTP
   interface.
5. **Python lab** — extend [`lab_clickhouse_connect.py`](../../lab_clickhouse_connect.py) to read
   `don_hang.csv` into a DataFrame and `insert_df` it.

## Exam checklist

- [ ] I can write all four `INSERT` forms from memory and know when each applies.
- [ ] I can explain why **many small inserts create too many parts** and how async inserts fix it.
- [ ] I know the difference between `async_insert` and `wait_for_async_insert`.
- [ ] I can name the input format for a given requirement (binary vs text, schema-in-data vs
      schema-in-table).
- [ ] I know which columns are **excluded** from an insert (`ALIAS`, `MATERIALIZED`) and which are
      **resolved to defaults** when omitted.
- [ ] I can describe the **Kafka engine + materialized view** ingestion pattern.
- [ ] I can bulk-load a file via CLI, HTTP, and Python and reason about batch sizes (~100k–1M rows).
- [ ] I can use `clickhouse_connect` for `query`, `query_df`, `insert`, `insert_df`, and `command`.

> Related: [07-data-management](../07-data-management/README.md) covers what happens to data *after*
> it is ingested (mutations, TTL, backups).
