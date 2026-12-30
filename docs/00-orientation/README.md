# Module 00 — Orientation

## Overview

This module sets the mental model you need before touching any SQL: **what ClickHouse is**,
**how it is built**, **why column orientation changes everything**, and **where it is (and is not)
the right tool**. Orientation content is the foundation every later module builds on — schema design,
engine choice, and query optimization all assume you understand the storage model and the
OLAP workload it targets. An engineer who skips this module tends to write row-store habits
(wide `SELECT *`, point lookups, frequent `UPDATE`) into a column store and gets poor results.

## Learning objectives

By the end of this module you will be able to:

- Define ClickHouse precisely: an open-source, column-oriented OLAP DBMS written in C++ with
  vectorized (SIMD) execution.
- Describe the deployment topology: **clusters → shards → replicas**, and the role of the MergeTree
  storage model and immutable **parts**.
- Explain the difference between **OLAP and OLTP** in terms of physical layout (column vs row),
  read amplification, compression, and which workloads each wins.
- Match real workloads — real-time analytics, observability/logs, time-series, product analytics,
  data warehousing — to ClickHouse, and list its **limitations** (no cross-table ACID transactions,
  asynchronous mutations for UPDATE/DELETE, constrained join model, not for point lookups).
- Connect concepts to the repo's real ClickHouse Cloud lab environment.

## Topics

| # | Topic | Description |
| --- | --- | --- |
| 01 | [What is ClickHouse?](01-what-is-clickhouse.md) | Definition, lineage, column-oriented design, vectorized engine, MergeTree parts. |
| 02 | [Architecture](02-architecture.md) | Storage engine, clusters/shards/replicas, MergeTree storage model, SIMD execution, query pipeline. |
| 03 | [OLAP vs OLTP](03-olap-vs-oltp.md) | Row vs column store, read amplification, compression, when each wins, hybrid patterns. |
| 04 | [Use Cases & Limitations](04-use-cases-and-limitations.md) | Real-time analytics, observability, time-series, product analytics, DW; and what ClickHouse is not for. |

## Hands-on labs

Each topic file ends with a **Hands-on Lab** section that runs against the repo's ClickHouse Cloud
service. All labs share the same environment:

| Piece | Value |
| --- | --- |
| Service | ClickHouse Cloud (AWS `ap-southeast-1`) |
| Endpoint | `https://<host>:8443` (TLS, HTTP) |
| HTTP user | `default` (credentials in `.env`) |
| Python client | `clickhouse_connect` |
| Sample data | [`don_hang.csv`](../../don_hang.csv) — Vietnamese F&B orders |

The orientation labs are intentionally light (mostly `SELECT 1`, `system.*` introspection, and a
first read of `don_hang`) so you can confirm connectivity before the heavier modules. Full setup
steps live in [Module 01 — Getting Started](../01-getting-started/README.md).

## Exam checklist

- [ ] I can define ClickHouse as an **open-source, column-oriented OLAP DBMS in C++** with a
      **vectorized execution engine**.
- [ ] I can explain **clusters → shards → replicas** and when each is relevant.
- [ ] I can describe the **MergeTree storage model**: immutable parts, background merges,
      `ORDER BY` as the sort key / sparse primary index.
- [ ] I can contrast **OLAP vs OLTP**: column store vs row store, read amplification, compression.
- [ ] I can list ClickHouse **use cases** and **limitations** without overstating capabilities.
- [ ] I can state that `UPDATE`/`DELETE` are **asynchronous mutations**, not row-by-row writes.
- [ ] I can name at least three real scenarios where ClickHouse is the wrong tool.

## References

- ClickHouse documentation — [Introduction](https://clickhouse.com/docs/en/intro)
- ClickHouse documentation — [MergeTree engine](https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/mergetree)
- ClickHouse Academy — [official training & certification](https://clickhouse.com/learn)
- Next module: [01 — Getting Started](../01-getting-started/README.md)
