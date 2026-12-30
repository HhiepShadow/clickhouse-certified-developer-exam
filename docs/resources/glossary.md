# ClickHouse Glossary (A–Z)

> One-to-two line definitions of the terms used throughout these docs and on the exam.
> Terms in `code` are ClickHouse keywords/identifiers.

---

## A

- **Aggregate function** — A function that summarises many rows into one value (`sum`, `avg`, `uniq`).
- **`AggregateFunction(...)`** — A column type that stores a *partial aggregate state* rather than a
  final value; used with `AggregatingMergeTree`.
- **Aggregate combinator** — A suffix that modifies an aggregate, e.g. `countIf`, `sumArray`, `avgState`,
  `quantileMerge`, `uniqOrDefault`.
- **`ASOF JOIN`** — A JOIN that matches each row to the nearest row on an ordered key (`>=`/`<=`), not just exact equality.
- **`Array(T)`** — A natively supported list of values of type `T`, indexable with 1-based indexing.
- **`async_insert`** — A setting that buffers many small inserts server-side and flushes them as fewer,
  larger parts.

## B

- **Bloom filter index** — A data-skipping index for set-membership tests on a column (`bloom_filter`).
- **`Buffer` engine** — An engine that buffers inserts in memory and flushes them to a destination table.

## C

- **ClickHouse Keeper** — The built-in coordination service (ZooKeeper-compatible) used for replication and DDL.
- **Codec** — The compression algorithm applied to a column (`LZ4` default, `ZSTD`, `Delta`, `DoubleDelta`,
  `Gorilla`, `T64`, `NONE`).
- **`CollapsingMergeTree(sign)`** — An engine that cancels `+1`/`-1` row pairs sharing a sorting key during merges.
- **Column-oriented** — Storage layout that keeps each column's values contiguous, ideal for analytics.
- **`CUBE`** — A `GROUP BY` modifier that produces subtotals for every combination of grouping columns.

## D

- **Data skipping index** — An optional index (`minmax`, `set`, `bloom_filter`, `tokenbf_v1`, `ngrambf_v1`)
  that lets queries skip granules; distinct from the primary key index.
- **Database engine** — The engine governing a database's metadata behaviour (`Atomic` default, `Ordinary`,
  `Memory`, `Replicated`, `Lazy`).
- **`Decimal(P,S)`** — An exact fixed-point numeric type with `P` precision and `S` scale; use for money.
- **Dictionary** — A key→attribute lookup structure (in memory or SSD-cached) queried with `dictGet`,
  an alternative to JOINs for small dimensions.
- **`Distributed`** — An engine that fans reads/writes out across a cluster's shards; stores no data itself.

## E

- **Engine** — The component defining how a table stores data and behaves (`MergeTree`, `Log`, `Kafka`, …).
- **`Enum8` / `Enum16`** — Types of named, ordered constants stored as small integers.

## F

- **`FINAL`** — A `SELECT` modifier that forces on-read deduplication/collapsing for MergeTree variants
  (slower; not needed for plain `MergeTree`).
- **`FixedString(N)`** — A string type of exactly `N` bytes (padded), useful for fixed-width codes.

## G

- **Grace hash join** — A JOIN algorithm that partitions and spills to disk, enabling large joins with
  bounded memory.
- **Granularity (index granularity)** — How many granules an index mark spans (`GRANULARITY n` in skip-index DDL).
- **Granule** — A block of `index_granularity` rows (default 8192); the smallest unit the primary index can skip.
- **`GROUP BY`** — The clause that groups rows for aggregation; supports `WITH TOTALS`/`ROLLUP`/`CUBE`.

## H

- **Hash join** — The default JOIN algorithm: builds an in-memory hash table from the right table.
- **`HAVING`** — Filters aggregation results *after* `GROUP BY`.

## I

- **`index_granularity`** — `MergeTree` setting (default 8192) defining the number of rows per granule and
  the primary index's resolution.
- **`INSERT ... FORMAT`** — Inserting from a specific input format (`CSV`, `JSONEachRow`, `Native`, …);
  the efficient bulk-insert path.

## J

- **JOIN** — Combining rows from two tables; types include `INNER`, `LEFT`, `RIGHT`, `FULL`, `CROSS`, `ANY`,
  `ASOF`, `SEMI`, `ANTI`.
- **`join_algorithm`** — Setting selecting the JOIN strategy (`hash`, `partial_merge`, `grace_hash`,
  `full_sorting_merge`, `direct`, `auto`).
- **`JSONEachRow`** — Newline-delimited JSON input/output format (one object per line).

## K

- **`Kafka` engine** — A table engine that consumes a Kafka topic as a queue; typically paired with a
  MaterializedView writing to MergeTree.

## L

- **Lightweight delete** — `DELETE FROM ... WHERE` that records a delete mask applied at read time instead of
  rewriting parts immediately.
- **`Log` / `TinyLog` / `StripeLog`** — Simple append-only engines with no primary index; for small tables.
- **`LowCardinality(T)`** — A storage wrapper dictionary-encoding a column with few distinct values.
- **`LZ4`** — The default, fast compression codec.

## M

- **Mark (`.mrk`)** — An entry in a part's index file giving the byte offset of a granule within a column file.
- **Materialized view (MV)** — A trigger-like object that writes rows produced by a `SELECT` into a target
  table as source data arrives.
- **`Memory` engine** — A RAM-only engine (no persistence) for small, ephemeral data.
- **`MergeTree`** — The core columnar engine; supports `ORDER BY`, `PARTITION BY`, primary index, TTL,
  sampling, and background merges.
- **`minmax` index** — A skip index storing the min/max of a column per index block; helps range filters.
- **Mutation** — An asynchronous `ALTER ... UPDATE`/`DELETE` that rewrites affected parts; tracked in
  `system.mutations`.

## N

- **`Native` format** — ClickHouse's internal binary columnar format; fastest for ClickHouse↔ClickHouse.
- **`Nested`** — A type defined as a set of parallel arrays (optionally `flatten_nested` disabled).
- **`Nullable(T)`** — A wrapper adding a null-map; cannot be in `ORDER BY`/`PRIMARY KEY` unless
  `allow_nullable_key = 1`.
- **`Null` engine** — An engine that discards all inserted data; useful in pipelines.

## O

- **`ORDER BY`** — Defines the sorting key within each partition; it also becomes the default primary key.
- **`OPTIMIZE TABLE ... FINAL`** — Forces a merge (applying engine dedup/sum/collapse on demand); expensive.

## P

- **Part** — An immutable physical data file produced by an insert; merged into larger parts in the background.
- **Partition** — A logical group of data defined by `PARTITION BY`; dropping a partition is an instant bulk delete.
- **`PARTITION BY`** — Coarse physical grouping key (e.g. `toYYYYMM(date)`); keep it coarse.
- **`PREWHERE`** — An optimisation that applies a cheap filter before reading remaining columns (often automatic).
- **`PRIMARY KEY`** — The sparse index that prunes granules; defaults to the `ORDER BY` expression and must be
  a prefix of it.
- **Projection** — An extra pre-sorted/pre-aggregated copy of a table's data stored within the same table and
  used transparently by the optimizer.

## Q

- **`QUOTA`** — A limit on resource usage (e.g. queries/hour, rows read) enforced per user.
- **`query_log`** — System table recording finished queries (`QueryStart`, `QueryFinish`, exceptions) with
  timings, rows, and bytes.

## R

- **Replica** — A copy of a shard's data kept in sync via Keeper/ZooKeeper.
- **`ReplicatedMergeTree`** — The replication-aware MergeTree variant; all replicas are read-writable.
- **`ReplacingMergeTree([ver])`** — An engine that keeps one row per sorting key during merges
  (highest `ver` wins); needs `FINAL` for guaranteed dedup on read.
- **Replication queue** — The per-replica queue of pending replication actions (`system.replication_queue`).
- **`ROLLUP`** — A `GROUP BY` modifier producing hierarchical subtotals.
- **Row policy** — A filter attached to a user/role restricting which rows a `SELECT`/mutation can see.

## S

- **Shard** — A horizontal slice of a table's data spread across cluster nodes.
- **Skip index** — See *data skipping index*.
- **Sparse index** — The primary index: one mark per granule, not per row.
- **Settings profile** — A named collection of settings assignable to users/roles (`CREATE SETTINGS PROFILE`).
- **`SummingMergeTree`** — An engine that sums non-key numeric columns during merges; query with an explicit
  `GROUP BY`/`sum()`.
- **`S3` engine / `s3()` function** — Reading and writing objects in S3-compatible object storage directly.
- **System tables** — The `system.*` tables describing server state, metrics, logs, and metadata.

## T

- **`T64`** — A codec for integer columns with a limited range (compresses a range into small values).
- **`tokenbf_v1`** — A skip index using a bloom filter over string tokens; helps token/`LIKE` filters.
- **`TTL`** — A rule that expires or moves/aggregates rows once a condition/age is met; enforced on merges.
- **`Tuple(...)`** — A fixed, heterogeneous ordered set of values.

## U

- **`UInt64` etc.** — Unsigned integer types of a given bit width (`UInt8`…`UInt256`, `Int8`…`Int256`).
- **`uniq`** — An approximate distinct-count aggregate (fast, low memory); `uniqExact` is exact.
- **`UUID`** — A 16-byte universally-unique identifier type; generate with `generateUUIDv4`.

## V

- **`VersionedCollapsingMergeTree(sign, ver)`** — Like `CollapsingMergeTree` but tolerates out-of-order
  inserts via a version column.
- **View** — A stored `SELECT` (`CREATE VIEW`) or a `MATERIALIZED VIEW` that triggers writes.

## W

- **Window function** — A function over a partition/frame of rows (`OVER (PARTITION BY ... ORDER BY ...)`),
  e.g. `ROW_NUMBER`, `LAG`, `sum() OVER (...)`. 
- **Write-Ahead Log (WAL)** — A `MergeTree` setting (`use_wal`) durably logging inserts so small parts
  survive restarts.

## Z

- **`ZSTD`** — A strong general-purpose compression codec (`ZSTD(level)`); trades CPU for size.
- **ZooKeeper** — The external coordination service (or ClickHouse Keeper) enabling replication and
  replicated DDL.

---

## Related

- [Resources index](README.md)
- [Exam cheatsheet](../exam/03-cheatsheet.md)
- [Exam hub](../exam/README.md)
