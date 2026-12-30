# 03 — Table Engines

> Module: 03-table-engines | Difficulty: Intermediate | Exam weight: High

## Overview

A ClickHouse **table engine** decides how a table stores data, whether that data is sorted,
merged, deduplicated or pre-aggregated in the background, and how queries read it. The engine is
the single biggest lever on both **performance** and **correctness of results** — two tables with
identical schemas can return completely different rows after a background merge.

This module covers the **MergeTree family in depth** (the highest-weight topic on the exam), the
**Log family**, **special-purpose engines**, and **integration engines**, and ends with a
**decision guide** that maps workloads to engines.

## Learning objectives

- Explain how MergeTree stores **parts**, **granules** and a **sparse primary index**, and how
  **background merges** change the on-disk layout over time.
- Choose `ORDER BY`, `PRIMARY KEY` and `PARTITION BY` for a given workload.
- Predict the exact result of each MergeTree variant **after merges** — Replacing, Summing,
  Aggregating, Collapsing and VersionedCollapsing — which is the #1 exam trap.
- Use `FINAL`, `OPTIMIZE ... FINAL`, and the `is_deleted` cleanup of `ReplacingMergeTree`.
- Implement the canonical **AggregatingMergeTree + materialized view + `*State`/`*Merge`** pattern.
- Know when to use the **Log family** and **special engines** (Memory, Buffer, Distributed,
  Dictionary, File, Null, Merge, Set, URL).
- Map workloads to engines with a comparison table, and recognise anti-patterns.

## Topics

### 01 — MergeTree family

| # | Topic | One-liner |
| --- | --- | --- |
| 1 | [01-merge-tree](01-merge-tree-family/01-merge-tree.md) | The base engine: parts, granules, `ORDER BY`/`PRIMARY KEY`/`PARTITION BY`, merges. |
| 2 | [02-replacing-merge-tree](01-merge-tree-family/02-replacing-merge-tree.md) | De-duplicate rows by the sort key (keep latest by version). |
| 3 | [03-summing-merge-tree](01-merge-tree-family/03-summing-merge-tree.md) | Sum numeric columns that are *not* in the sort key, at merge time. |
| 4 | [04-aggregating-merge-tree](01-merge-tree-family/04-aggregating-merge-tree.md) | Store `AggregateFunction` states; the canonical MV aggregation pattern. |
| 5 | [05-collapsing-merge-tree](01-merge-tree-family/05-collapsing-merge-tree.md) | Row folding with `sign = 1 / -1`. |
| 6 | [06-versioned-collapsing-merge-tree](01-merge-tree-family/06-versioned-collapsing-merge-tree.md) | `sign` + `version` folding with deterministic ordering. |

### 02 — Log family

| # | Topic | One-liner |
| --- | --- | --- |
| 1 | [01-tiny-log-stripe-log-log](02-log-family/01-tiny-log-stripe-log-log.md) | TinyLog / StripeLog / Log — write-once append-only tables, no merges. |

### 03 — Special engines

| # | Topic | One-liner |
| --- | --- | --- |
| 1 | [01-memory-and-buffer](03-special-engines/01-memory-and-buffer.md) | `Memory` (RAM lookup) and `Buffer` (in-memory write batching). |
| 2 | [02-distributed](03-special-engines/02-distributed.md) | `Distributed` — parallel reads/writes across shards; **stores no data**. |
| 3 | [03-dictionary-engine](03-special-engines/03-dictionary-engine.md) | `Dictionary` table engine for `dictGet` lookups. |
| 4 | [04-file-and-null](03-special-engines/04-file-and-null.md) | `File` (on-disk format readers) and `Null` (sink, MV source). |
| 5 | [05-integration-engines](03-special-engines/05-integration-engines.md) | `Merge`, `Set`, `URL`, Kafka, MySQL, PostgreSQL, S3, JDBC — awareness level. |

### Cross-cutting

| # | Topic | One-liner |
| --- | --- | --- |
| 1 | [04-choosing-an-engine](04-choosing-an-engine.md) | Decision guide, comparison table and anti-patterns. |

## Hands-on labs

Every topic file ends with a self-contained lab using the repo's `don_hang.csv`
(`order_id UInt32, order_time DateTime, city LowCardinality(String),
product LowCardinality(String), quantity UInt8, unit_price UInt32`) and the
`clickhouse_connect` client. The capstone lab is in
[04-choosing-an-engine](04-choosing-an-engine.md#6-hands-on-lab).

## Exam checklist

- [ ] I can draw how a MergeTree table is stored (parts → columns → granules → sparse index).
- [ ] I can explain the difference between `ORDER BY` and `PRIMARY KEY`.
- [ ] I can state, for each variant, **what survives a merge** and **what only survives with `FINAL`**.
- [ ] I know that `SummingMergeTree` and `ReplacingMergeTree` results are **non-deterministic until merge**.
- [ ] I can write the AggregatingMergeTree + MV + `*State`/`*Merge` pipeline from memory.
- [ ] I know that `Distributed` stores no data and that `Distributed` ≠ `Replicated`.
- [ ] I can name three cases where a `Log`-family engine is acceptable and where it is a bug.
- [ ] I can pick an engine for: dedup upserts, running counters, event streams, lookups, CDC, buffering.
