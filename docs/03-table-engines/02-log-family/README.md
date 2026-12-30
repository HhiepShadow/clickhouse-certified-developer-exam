# 02 — Log Family

## Overview

The **Log family** (`TinyLog`, `StripeLog`, `Log`) is the lightweight half of ClickHouse storage.
Unlike MergeTree, these engines **never merge parts** and keep no persistent index — every inserted
block is stored as-is, appended. They are cheap and simple, which makes them useful for small,
write-once, read-whole tables (lookups, staging, logs from scripts), and dangerous for anything
else.

The exam expectation is: **know when NOT to use them**. If a table is large, needs indexes, needs
deduplication/aggregation, or receives frequent small inserts, a Log engine is the wrong choice.

## Learning objectives

- State the storage layout of `TinyLog`, `StripeLog` and `Log` and how they differ.
- Identify the three legitimate use cases for a Log engine.
- Recognise the anti-patterns (big tables, point lookups, frequent updates, aggregations).
- Know that Log engines have no primary index and cannot run MergeTree-family optimisations.

## Topics

| # | Topic | One-liner |
| --- | --- | --- |
| 1 | [01-tiny-log-stripe-log-log](01-tiny-log-stripe-log-log.md) | `TinyLog` / `StripeLog` / `Log` — layout, use cases and strict limits. |

## Hands-on labs

A single lab in the topic file: create the three engines, insert, and observe that parts never merge
and that there is no index to prune.

## Exam checklist

- [ ] I can describe how each of the three engines lays data out on disk.
- [ ] I know Log engines never merge and keep no persistent index.
- [ ] I can name valid use cases (small lookup table, staging, whole-table scans) and invalid ones.
- [ ] I know which Log engine supports concurrent reads and which does not.
- [ ] I would never choose a Log engine for a large or frequently-updated table.
