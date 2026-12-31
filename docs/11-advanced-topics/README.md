# Module 11 — Advanced Topics

> Difficulty: advanced | Study priority: **awareness level** (you should recognize the concepts, the key DDL, and when to reach for them).

## Overview

This module covers the ClickHouse capabilities that turn a single-node warehouse into a distributed, integrated
platform. They are *awareness-level* for the exam: you are expected to know **what** each feature is, the **core
DDL/keyword**, and **when to use it** — not necessarily to operate a production cluster from scratch.

Three pillars:

1. **Replication & sharding** — Replicated*MergeTree engines, ClickHouse Keeper, the replication log, quorum
   inserts, and the vocabulary of shards vs replicas.
2. **Distributed DDL & clusters** — the `Distributed` table engine (a routing layer, not storage), cluster
   definitions via `remote_servers`, `ON CLUSTER` DDL, and distributed aggregation settings.
3. **Integrations** — Kafka/S3/MySQL/PostgreSQL engines, table functions (`remote`, `url`, `s3`, `mysql`,
   `postgresql`, `file`), named collections, and consuming ClickHouse from BI tools (Grafana, Superset, Metabase).

## Learning objectives

By the end of this module you can:

- Explain why replicas exist and how ClickHouse Keeper replaces ZooKeeper.
- Describe the replication log, `ReplicatedMergeTree` parameters, and quorum inserts (`insert_quorum`).
- Define shard vs replica and how a cluster combines them.
- Explain that a `Distributed` table stores **no data** and describe read/write fan-out.
- Use `ON CLUSTER` DDL and know the relevant distributed-aggregation settings.
- Distinguish engine tables from table functions for Kafka/S3/MySQL/PostgreSQL.
- Explain how BI tools connect to ClickHouse (HTTP/native drivers).

## Topics

- [`01-replication-and-sharding.md`](01-replication-and-sharding.md) — Replicated engines, Keeper, replication log, quorum, sharding.
- [`02-distributed-ddl-and-clusters.md`](02-distributed-ddl-and-clusters.md) — `Distributed` engine, `remote_servers`, `ON CLUSTER`, aggregation settings.
- [`03-integrations.md`](03-integrations.md) — Kafka/S3/MySQL/PostgreSQL, table functions, BI tooling.

## Hands-on labs

Each topic ships an awareness lab you can run on a single node or adapt to a local cluster:

1. Create a `ReplicatedMergeTree` table (single-node with `{replica}` macro), inspect `system.replicas`.
2. Define a one-shard cluster and query a table through a `Distributed` table with `ON CLUSTER` DDL.
3. Read a CSV/URL/S3 object via table functions and consume a Kafka topic into a MergeTree with a MV.

## Exam checklist

- [ ] I can explain replica vs shard without hesitating.
- [ ] I know `ReplicatedMergeTree`'s ZK path argument and the `{replica}`/`{shard}` macros.
- [ ] I know ClickHouse Keeper is a drop-in ZooKeeper replacement and why it's used.
- [ ] I can describe the replication log and quorum inserts (`insert_quorum`).
- [ ] I know a `Distributed` table holds no data and needs a `remote_servers` cluster.
- [ ] I can write `... ON CLUSTER <name>` DDL.
- [ ] I can name the Kafka/S3/MySQL/PostgreSQL engines and the matching table functions.
- [ ] I know named collections bundle credentials/endpoints for reuse.

## Cross-references

- Engine internals: [`../03-table-engines`](../03-table-engines/)
- Ingestion patterns: [`../06-data-ingestion`](../06-data-ingestion/)
- Security for integration credentials: [`../10-security-access-control`](../10-security-access-control/)
- Practice questions index: [`../exam/practice-questions/`](../exam/practice-questions/)
