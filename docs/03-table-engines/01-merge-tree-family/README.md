# 01 — MergeTree Family

## Overview

The **MergeTree** family is the workhorse of ClickHouse and the **highest-weight topic** on the
Certified Developer exam. All members share the same storage machinery: data is written into
immutable **parts**, sorted by the `ORDER BY` key, indexed with a sparse primary index, and
continuously merged in the background. Each variant only changes **what happens during a merge**
— whether rows are de-duplicated, summed, collapsed, or replaced by aggregate states.

The exam rarely asks "what is the syntax of engine X". It asks *"given these inserts and a merge,
what rows does this table contain?"*. That is exactly what this sub-module drills.

## Learning objectives

- Describe how MergeTree parts, granules and the sparse primary index work together.
- Distinguish `ORDER BY` (the sort key, defines the index) from `PRIMARY KEY` (an optional prefix).
- Choose a partition key that keeps part counts healthy.
- Predict the merged result of `ReplacingMergeTree`, `SummingMergeTree`,
  `AggregatingMergeTree`, `CollapsingMergeTree` and `VersionedCollapsingMergeTree`.
- Know when the query must add `FINAL` (or `GROUP BY`) to be correct *before* a merge completes.
- Use `OPTIMIZE TABLE ... FINAL` to force a merge for testing.

## Topics

| # | Topic | One-liner |
| --- | --- | --- |
| 1 | [01-merge-tree](01-merge-tree.md) | The base engine: storage layout, keys, partitions, merges. |
| 2 | [02-replacing-merge-tree](02-replacing-merge-tree.md) | Keep one row per sort key (the latest by version). |
| 3 | [03-summing-merge-tree](03-summing-merge-tree.md) | Sum numeric columns outside the sort key during merges. |
| 4 | [04-aggregating-merge-tree](04-aggregating-merge-tree.md) | Persist `AggregateFunction` states; MV + `*State`/`*Merge`. |
| 5 | [05-collapsing-merge-tree](05-collapsing-merge-tree.md) | Fold `sign = +1` / `-1` row pairs. |
| 6 | [06-versioned-collapsing-merge-tree](06-versioned-collapsing-merge-tree.md) | `sign` + `version` folding with deterministic order. |

## Hands-on labs

Each topic file contains its own lab against `don_hang.csv`. Read them in order: 01 builds the
mental model, 02–06 each mutate **one** behaviour (dedup, sum, aggregate, collapse) so the
differences stand out under `OPTIMIZE ... FINAL`.

## Exam checklist

- [ ] I can explain parts → granules → sparse index without notes.
- [ ] I can state the one-line rule for each variant's merge behaviour.
- [ ] I know `FINAL` is a **query-time** correction, not a storage guarantee.
- [ ] I know `ReplacingMergeTree` de-dups by the **sort key**, not the primary key.
- [ ] I know `SummingMergeTree` only sums columns **not in the sort key**, and only numeric ones.
- [ ] I know `AggregatingMergeTree` needs `*State` on write and `*Merge` on read.
- [ ] I know `CollapsingMergeTree` requires `sum(x * sign)` and `HAVING sum(sign) > 0`.
