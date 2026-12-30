# Module 04 — Schema Design

Schema design is where ClickHouse performance is won or lost. Long before a single row is read, the
`ORDER BY`, `PARTITION BY`, skip indexes, projections, codecs and materialized views you choose decide how much
data the engine must touch. This module covers the six high-impact schema levers and is one of the
**highest-weight domains** on the ClickHouse Certified Developer exam.

> Audience: engineers preparing for the ClickHouse Certified Developer exam.
> All labs target the repo's ClickHouse Cloud environment and the [`don_hang.csv`](../../don_hang.csv) dataset.

## Overview

ClickHouse is column-oriented and stores data **sorted on disk** by the table's `ORDER BY` (sorting) key.
Queries exploit that order through the **sparse primary index** to skip whole blocks of rows ("granules")
instead of scanning them. Everything in this module is about maximising the data that can be skipped and
minimising the bytes read and decompressed.

The six topics form a pipeline, each building on the previous one:

1. **Sort order** (`ORDER BY` / primary index) — the foundation everything else builds on.
2. **Partitioning** — coarse-grained pruning and data-lifecycle management.
3. **Skip indexes** — secondary pruning for columns not covered by the sort key.
4. **Projections** — alternate sort orders / pre-aggregations stored inside the same table.
5. **Codecs** — fewer bytes on disk and in memory.
6. **Materialized views** — precompute results at insert time.

## Learning objectives

By the end of this module you will be able to:

- Explain how the sparse primary index works (marks, granules, `index_granularity`) and how it prunes data.
- Choose and order `ORDER BY` columns for a given workload, including the ascending-cardinality rule.
- Select a `PARTITION BY` expression, justify the granularity trade-off, and read `system.parts`.
- Pick the right skip-index type (`minmax`, `set`, `bloom_filter`, `tokenbf_v1`, `ngrambf_v1`, text index).
- Add and use projections, and explain projections vs materialized views.
- Match column codecs (`Delta`, `DoubleDelta`, `Gorilla`, `T64`, `ZSTD`, `LZ4`) to data shapes.
- Build a materialized view that maintains an aggregation incrementally using `*State` / `*Merge`.

## Topics

| # | Topic | Focus |
| --- | --- | --- |
| 01 | [Primary Key & ORDER BY](01-primary-key-and-order-by.md) | Sparse index, granule pruning, cardinality ordering |
| 02 | [Partitioning](02-partitioning.md) | `PARTITION BY`, partition pruning, part management |
| 03 | [Skip Indexes](03-skip-indexes.md) | `minmax`, `set`, bloom filters, token/ngram, text index |
| 04 | [Projections](04-projections.md) | Alternate sort orders & pre-aggregation, vs MVs |
| 05 | [Codecs & Compression](05-codecs-and-compression.md) | `CODEC(...)`, matching codec to data shape |
| 06 | [Materialized Views](06-materialized-views.md) | Insert triggers, `AggregatingMergeTree`, refreshable MVs |

## Hands-on labs

Each topic file ends with a runnable lab. Suggested end-to-end flow on the `don_hang` dataset:

1. Create a `MergeTree` table with a deliberate `ORDER BY` and load `don_hang.csv` (topic 01).
2. Recreate it partitioned by `toYYYYMM(order_time)` and compare part counts (topic 02).
3. Add a `minmax` and a `bloom_filter` index and verify pruning with `system.query_log` (topic 03).
4. Add a projection for a city-level aggregate and confirm it is used (topic 04).
5. Apply `Delta` / `ZSTD` codecs and compare `system.parts` sizes (topic 05).
6. Build a `SummingMergeTree` + MV pair for daily revenue (topic 06).

## Exam checklist

- [ ] I can define `ORDER BY` and explain why its column order matters.
- [ ] I can state the default `index_granularity` and what a mark is.
- [ ] I know the primary key must be a **prefix** of the sorting key.
- [ ] I order primary-key columns by **ascending cardinality** and can justify it (generic exclusion search).
- [ ] I choose `PARTITION BY toYYYYMM(...)` for time-series data and can explain why not to over-partition.
- [ ] I can name each skip-index type and the predicate it accelerates.
- [ ] I can write `ALTER TABLE ... ADD PROJECTION ...` and describe how it differs from a MV.
- [ ] I can match `DoubleDelta`, `Gorilla`, `T64`, `ZSTD` to the right columns.
- [ ] I can explain that a MV is an insert trigger, not a view, and build the `*State`/`*Merge` pattern.
