# Module 08 — Internals & Optimization

> Study module for the **ClickHouse Certified Developer** exam.
> Domain: **Storage internals & optimization** (high weight) + **Operations** (medium weight).

## Overview

This module opens the hood of a `MergeTree` table. Understanding how data is physically stored —
**parts**, **granules**, **marks**, the **primary index** — and how a query moves through the
**execution pipeline** is what separates a ClickHouse *user* from a ClickHouse *developer*.

Every optimization technique you will meet elsewhere in this guide (sorting keys, skip indexes,
projections, codecs, `PREWHERE`, settings tuning) is a direct consequence of the storage and
execution model described here. Learn the *why*, and the *what* becomes obvious.

Prerequisites: [Module 03 — Table Engines](../03-table-engines/) (MergeTree family) and
[Module 04 — Schema Design](../04-schema-design/) (`ORDER BY`, `PARTITION BY`, skip indexes).

## Learning objectives

After this module you will be able to:

- Explain what a **data part** is, how `INSERT` creates one, and how **background merges** combine them.
- Read `system.parts` / `system.parts_columns` and diagnose **too many parts** (`TOO_MANY_PARTS`).
- Describe **granules**, **marks**, and the **sparse primary index**, and how primary-key pruning works.
- Trace a query through the **pipeline** (reading → `PREWHERE` → aggregation → merge) and reason about `max_threads`.
- Use **`EXPLAIN`**, **`EXPLAIN PIPELINE`**, `trace_log`, and the query profiler to find bottlenecks.
- Tune the settings that actually move the needle in production (`max_threads`, memory limits, join algorithm, ...).

## Topics

| # | File | Focus | Exam weight |
| --- | --- | --- | --- |
| 01 | [01-parts-and-merges.md](01-parts-and-merges.md) | Parts, merges, active/inactive parts, part sizing, `OPTIMIZE ... FINAL` | High |
| 02 | [02-marks-and-granules.md](02-marks-and-granules.md) | `index_granularity`, granule pruning, marks, sparse index, minmax index | High |
| 03 | [03-query-execution-pipeline.md](03-query-execution-pipeline.md) | Vectorized blocks, processors, `PREWHERE`, parallel replicas, `max_threads` | Medium |
| 04 | [04-profiling-and-performance.md](04-profiling-and-performance.md) | `EXPLAIN`, pipeline analysis, `trace_log`, query profiler, `query_log` metrics | Medium |
| 05 | [05-tuning-settings.md](05-tuning-settings.md) | Memory/CPU/insert/join settings, `SET`, query-level `SETTINGS`, profiles | High |

## Hands-on labs

Each topic file ends with a **Hands-on Lab** runnable against the repo's ClickHouse Cloud instance
(`don_hang.csv`, `clickhouse_connect`). Together they build one story:

1. **Lab 01** — insert in many small batches, watch parts grow, then `OPTIMIZE ... FINAL`.
2. **Lab 02** — inspect `primary.idx` behavior by pruning on `city` / `order_time`.
3. **Lab 03** — compare `max_threads` settings and observe thread fan-out.
4. **Lab 04** — capture `EXPLAIN PIPELINE` + `system.query_log` for one query.
5. **Lab 05** — reproduce `MEMORY_LIMIT_EXCEEDED`, then fix it with the right setting.

## Exam checklist

- [ ] I can define **part**, **granule**, **mark**, **sparse index** in one sentence each.
- [ ] I know the default `index_granularity` (**8192**) and that the primary index is **sparse** (one entry per granule).
- [ ] I can read `system.parts` and explain `active`, `level`, `part_type`, `rows`, `bytes_on_disk`.
- [ ] I know the causes of `TOO_MANY_PARTS` and at least two fixes.
- [ ] I can read `EXPLAIN PIPELINE` output and identify the reading, filtering, and aggregating stages.
- [ ] I know how to read rows/bytes from `system.query_log` and where a flamegraph comes from.
- [ ] I can name and explain the effect of the top 10 settings (`max_threads`, `max_memory_usage`, external group by/sort, `max_insert_threads`, `optimize_read_in_order`, `join_algorithm`, ...).

---

← [Module 07 — Data Management](../07-data-management/) · [Docs index](../README.md) · [Module 09 — Monitoring & Operations](../09-monitoring-and-operations/) →
