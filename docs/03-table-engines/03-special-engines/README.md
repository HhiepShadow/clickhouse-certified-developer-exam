# 03 — Special Engines

## Overview

Between the MergeTree family and the Log family sit the **special-purpose engines**: in-memory
tables, write buffers, the distributed query layer, dictionaries, on-disk file readers, a null sink,
and a set of **integration engines** that expose external systems (Kafka, MySQL, PostgreSQL, S3,
JDBC...) as ClickHouse tables.

These engines rarely store data the way MergeTree does. Some hold nothing at all (`Null`, `Merge`,
`Distributed`), some hold everything in RAM (`Memory`), and some forward reads/writes to an external
system (`Kafka`, `MySQL`...). Knowing **what the engine actually stores** is the core exam skill.

## Learning objectives

- Explain what each special engine stores (or does not store) and its lifecycle.
- Use `Memory` for RAM lookups and `Buffer` to batch small inserts into a target table.
- Understand that `Distributed` is a **query layer**, not a storage engine, and that it differs from
  replication.
- Query dictionaries through the `Dictionary` engine and `dictGet`.
- Read external files with `File`, discard data with `Null`, and unify tables with `Merge`.
- Recognise integration engines and their direction of data flow (pull vs push).

## Topics

| # | Topic | One-liner |
| --- | --- | --- |
| 1 | [01-memory-and-buffer](01-memory-and-buffer.md) | `Memory` (RAM, non-persistent) and `Buffer` (in-memory write batching). |
| 2 | [02-distributed](02-distributed.md) | `Distributed` — parallel reads/writes across a cluster; stores no data. |
| 3 | [03-dictionary-engine](03-dictionary-engine.md) | `Dictionary` table engine for `dictGet` / dictionary JOINs. |
| 4 | [04-file-and-null](04-file-and-null.md) | `File` (on-disk format reader) and `Null` (sink; MV source). |
| 5 | [05-integration-engines](05-integration-engines.md) | `Merge`, `Set`, `URL`, Kafka, MySQL, PostgreSQL, S3, JDBC. |

## Hands-on labs

Each topic file has a short lab. The `Distributed` lab is conceptual (a single-node cluster
definition) so it stays runnable on ClickHouse Cloud.

## Exam checklist

- [ ] I know `Memory` loses data on restart and is limited to one part.
- [ ] I know `Buffer` is a *write* buffer and eventually flushes to a target table.
- [ ] I know `Distributed` stores no data; it reads/writes the underlying shard tables.
- [ ] I know `Distributed` ≠ `Replicated` (sharding vs copies of the same data).
- [ ] I know the `Dictionary` engine exposes dictionaries for `dictGet`.
- [ ] I know `Null` still fires materialized views even though it stores nothing.
- [ ] I know `File` reads a specific on-disk format; `Merge`/`Set`/`URL` roles.
- [ ] I can name the integration engines and their direction of data flow.
