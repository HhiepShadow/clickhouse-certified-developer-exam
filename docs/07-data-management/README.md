# Module 07 — Data Management

## Overview

Once data is in ClickHouse, you must be able to **change it, expire it, enrich it, and protect it**.
This module covers the four workhorse areas of data management — the exam domain *"Data management"*:

- **Mutating / deleting** existing rows (and why this is deliberately heavyweight).
- **TTL** for automatic data expiration and tiered storage.
- **Dictionaries** for fast lookup/enrichment (`JOIN` replacement).
- **Backups and partition operations** for moving, copying and safeguarding data.

The unifying theme is that ClickHouse is an **append-oriented** store: rows are written in immutable
**parts**, and "changing" data means **rewriting parts** or **dropping whole partitions**. Every
technique here is really a choice about *which parts get rewritten* and *when*.

## Learning objectives

After this module you can:

- Distinguish **heavyweight mutations** (`ALTER TABLE ... DELETE/UPDATE`) from **lightweight deletes**
  (`DELETE FROM`) and choose the right one.
- Use `mutations_sync` and monitor long-running mutations via `system.mutations`.
- Implement **column / table TTL**, `TTL ... DELETE`, and **tiered storage** (`TTL ... TO DISK/VOLUME`).
- Explain how TTL is applied **during merges** and tune `merge_with_ttl_timeout`.
- Define **dictionaries** in DDL with the correct **layout**, connect them to a **source**, and query
  them with `dictGet` / `dictGetOrDefault`.
- Take **BACKUP/RESTORE**, use **FREEZE**, and perform **partition operations**
  (`DETACH`/`ATTACH`, `DROP`, `MOVE PARTITION TO TABLE`).

## Topics

| # | File | Focus | Study priority |
| --- | --- | --- | --- |
| 1 | [01-mutations-and-deletes.md](01-mutations-and-deletes.md) | Mutations, lightweight deletes, partition drops, `system.mutations` | High |
| 2 | [02-ttl.md](02-ttl.md) | Column/table TTL, `TTL ... DELETE`, tiered storage, merge application | High |
| 3 | [03-dictionaries.md](03-dictionaries.md) | DDL dictionaries, layouts, sources, `dictGet` | High |
| 4 | [04-backups-and-partition-ops.md](04-backups-and-partition-ops.md) | BACKUP/RESTORE, FREEZE, partition ops | Medium |

## Hands-on labs

- **Mutation lab** — soft-delete and hard-delete rows from `don_hang`, watch `system.mutations`, then
  compare with partition-level `DROP PARTITION`.
- **TTL lab** — add a `TTL` to `don_hang` keyed on `order_time`; observe TTL merges.
- **Dictionary lab** — build a `cities` lookup table and a dictionary over it, then enrich `don_hang`
  with `dictGet`.
- **Backup lab** — `FREEZE` a partition and take a table `BACKUP`.

## Exam checklist

- [ ] I know why `ALTER TABLE ... UPDATE/DELETE` is called a *mutation* and that it rewrites parts.
- [ ] I can compare mutation `DELETE` with `DELETE FROM` (lightweight) and `DROP PARTITION`.
- [ ] I can check mutation status in `system.mutations`.
- [ ] I can write column TTL, table TTL, and TTL-to-disk/volume expressions.
- [ ] I understand TTL is enforced **during merges**, so deletion is not immediate.
- [ ] I can choose a dictionary layout (`flat`, `hashed`, `sparse_hashed`, `range_hashed`, `cache`,
      `complex_key_hashed`, `ip_trie`) for a given use case.
- [ ] I can define a dictionary over a ClickHouse table source and query it with `dictGetOrDefault`.
- [ ] I can take a `BACKUP`/`RESTORE` and perform `DETACH`/`ATTACH`/`DROP`/`MOVE PARTITION`.

> Related: [06-data-ingestion](../06-data-ingestion/README.md) covers how data gets in; this module
> covers what happens to it afterwards.
