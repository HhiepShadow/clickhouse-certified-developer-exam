# Exam Blueprint & Knowledge Domains

> A map of what the **ClickHouse Certified Developer** exam tests, domain by domain, with
> relative weight and the exact repo files to study for each.

---

## 1. How to read this blueprint

- The exam validates **practical, production-oriented** ClickHouse skills: modelling data,
  choosing engines, writing correct OLAP SQL, ingesting at scale, optimizing storage, managing
  data lifecycle, operating clusters, and controlling access.
- **Weights below are estimated** from the relative emphasis of the topics, not published by
  ClickHouse. The exam's official weighting is not guaranteed to match — always confirm the
  current blueprint on the official ClickHouse Academy page.

| Weight | Meaning |
| --- | --- |
| **High** | Core, heavily tested; expect multiple scenario questions. |
| **Medium** | Regularly tested; know the syntax and the "why". |
| **Low** | Awareness-level; usually one question or a distractor. |

---

## 2. Domain-by-domain table

| # | Domain | What it tests | Key skills | Docs | Weight |
| --- | --- | --- | --- | --- | --- |
| 1 | **Data modeling & types** | Choosing the right column types and schema | Numeric/String/Date/Enum types, `Nullable`, `LowCardinality`, `Array`/`Map`/`Tuple`, coercion rules, denormalization | [`../02-data-types/`](../02-data-types/), [`../04-schema-design/`](../04-schema-design/) | **High** |
| 2 | **Table engines** | MergeTree-family semantics and engine selection | MergeTree core, Replacing/Summing/Aggregating/Collapsing (+Versioned), Log/TinyLog/StripeLog, Memory, Distributed, Kafka | [`../03-table-engines/`](../03-table-engines/) | **High** |
| 3 | **Querying & functions** | Writing correct, efficient analytical SQL | Aggregations + `WITH TOTALS`/`ROLLUP`/`CUBE`, JOIN types & algorithms, window functions, array/HOF functions, subqueries | [`../05-querying/`](../05-querying/) | **High** |
| 4 | **Data ingestion** | Getting data in reliably and fast | `INSERT ... FORMAT`, `INSERT ... SELECT`, input formats (CSV/JSONEachRow/Parquet/Native), bulk load, `async_insert`, Kafka pipeline, client libraries | [`../06-data-ingestion/`](../06-data-ingestion/) | **Medium** |
| 5 | **Storage internals & optimization** | How data is stored and how to make it fast | Parts/merges, granules/marks, `ORDER BY`/`PARTITION BY`, primary index, skip indexes, codecs, projections, `OPTIMIZE` | [`../04-schema-design/`](../04-schema-design/), [`../08-internals-and-optimization/`](../08-internals-and-optimization/) | **High** |
| 6 | **Data management** | Lifecycle: change, expire, enrich | Mutations, lightweight `DELETE`, `ALTER ... UPDATE/DELETE`, `TTL`, dictionaries, partition operations, `MATERIALIZED VIEW` refresh | [`../07-data-management/`](../07-data-management/) | **Medium** |
| 7 | **Operations & monitoring** | Observe and troubleshoot a running server | `system.*` tables, `query_log`, metrics/events, `system.parts`/`merges`/`mutations`, replication queues, troubleshooting | [`../09-monitoring-and-operations/`](../09-monitoring-and-operations/) | **Medium** |
| 8 | **Security & access control** | Users, roles, and least privilege | `CREATE USER/ROLE`, `GRANT`/`REVOKE`, row policies, column-level grants, quotas, settings profiles | [`../10-security-access-control/`](../10-security-access-control/) | **Low–Medium** |

> **Cross-cutting**: replication & sharding (`../11-advanced-topics/`) appears as `Medium` context
> inside the engine/operations domains — know `ReplicatedMergeTree`, `Distributed`, shards, and
> ClickHouse Keeper at an awareness level.

---

## 3. Per-domain detail

### Domain 1 — Data modeling & types (High)

- **Tests**: can you pick a type that is correct *and* efficient, and do you understand the
  two "semantic" wrappers?
- **Know cold**:
  - Integer widths (`UInt8`…`UInt256`, `Int8`…`Int256`) and that unsigned matters.
  - `Decimal(P,S)` vs `Float` — money goes in `Decimal`.
  - `Date` / `Date32` / `DateTime` / `DateTime64` and **time zones**.
  - `String` vs `FixedString(N)`; `Enum8`/`Enum16`.
  - `Nullable(T)` — adds a null-map, can't be in `ORDER BY` key (unless `allow_nullable_key=1`).
  - `LowCardinality(T)` — dictionary encoding for few-unique-value columns.
  - `Array(T)`, `Map(K,V)`, `Tuple`, `Nested`.
- **Exam trap**: marking everything `Nullable` "just in case" — it costs performance and can
  break the sorting key.

### Domain 2 — Table engines (High)

- **Tests**: which engine to use for dedup / pre-aggregation / collapsing / plain append.
- **Know cold**:
  - `MergeTree(order_by, partition_by, ...)` — the default workhorse.
  - `ReplacingMergeTree` (optional version column) — dedup **at merge time**, needs `FINAL`.
  - `SummingMergeTree` — sums non-key numeric columns at merge.
  - `AggregatingMergeTree` — stores `AggregateFunction` states; pair with `-State`/`-Merge`.
  - `CollapsingMergeTree(sign)` / `VersionedCollapsingMergeTree(sign, version)`.
  - `Replicated*` variants require Keeper/ZooKeeper.
  - `Distributed` for sharding; `Kafka` + MV for streaming.
  - `Log`/`TinyLog`/`StripeLog` for small append-only; `Memory` for ephemeral.
- **Exam trap**: assuming `ReplacingMergeTree` dedups reads — it only *may* dedup during merges.

### Domain 3 — Querying & functions (High)

- **Tests**: aggregation semantics, JOIN behavior, window functions, arrays.
- **Know cold**:
  - `GROUP BY`, `HAVING`, `WITH TOTALS`, `ROLLUP`, `CUBE`.
  - JOIN types (`INNER/LEFT/RIGHT/FULL/CROSS/ANY/ASOF/SEMI/ANTI`) and algorithms
    (`hash`, `partial_merge`, `grace_hash`, `full_sorting_merge`, `direct`, `auto`).
  - Window functions: `ROW_NUMBER/RANK/DENSE_RANK/LAG/LEAD` and aggregate `OVER (...)`.
  - Arrays & HOFs: `arrayJoin`, `arrayFilter`, `arrayMap`, `groupArray`, `has`, `indexOf`.
- **Exam trap**: `arrayJoin` **multiplies rows** — it is not a filter.

### Domain 4 — Data ingestion (Medium)

- **Tests**: the right `INSERT` form and format, plus streaming/bulk mechanics.
- **Know cold**: `INSERT ... VALUES` vs `INSERT ... FORMAT`; `INSERT ... SELECT`; formats
  `CSV`/`CSVWithNames`, `JSONEachRow`, `Parquet`, `Native`, `Values`; `clickhouse-client -q`
  piping; `clickhouse-local`; bulk batching via `min_insert_block_size_rows`;
  `async_insert`; Kafka engine → MV → MergeTree; Python `clickhouse_connect`.
- **Exam trap**: one tiny row per `INSERT` → one part per insert → too many parts.

### Domain 5 — Storage internals & optimization (High)

- **Tests**: how a table is physically laid out and how to tune it.
- **Know cold**: parts vs partitions, granules (`index_granularity=8192`), primary (sparse)
  index, `.mrk` marks, background merges; `ORDER BY` = sorting key; skip indexes
  (`minmax`, `set`, `bloom_filter`, `tokenbf_v1`, `ngrambf_v1`); codecs (`LZ4`, `ZSTD`, `Delta`,
  `DoubleDelta`, `Gorilla`, `T64`); projections; `OPTIMIZE TABLE ... FINAL`.
- **Exam trap**: confusing `PARTITION BY` (physical grouping, coarse) with `ORDER BY` (sort
  order inside a partition, drives the primary index).

### Domain 6 — Data management (Medium)

- **Tests**: mutations, TTL, dictionaries.
- **Know cold**: `ALTER TABLE ... UPDATE/DELETE` are asynchronous **mutations**; synchronous
  lightweight `DELETE FROM ... WHERE`; `mutations_sync`; `system.mutations`; column/table
  `TTL` (`DELETE`, `TO VOLUME/DISK`, `GROUP BY`, `RECOMPRESS`); `CREATE DICTIONARY` with
  layouts (`flat`, `hashed`, `ssd_cache`, `complex_key_*`) and `dictGet`.
- **Exam trap**: expecting mutations to be instant; they rewrite whole parts.

### Domain 7 — Operations & monitoring (Medium)

- **Tests**: reading the right system table and interpreting it.
- **Know cold**: `system.parts`, `system.merges`, `system.mutations`, `system.processes`,
  `system.query_log` (`query_kind`, `type`, `query_duration_ms`), `system.replicas`,
  `system.replication_queue`, `system.metrics`, `system.events`, `system.asynchronous_metrics`.
- **Exam trap**: `query_log` only contains *finished* queries (so still-running work lives in
  `system.processes`).

### Domain 8 — Security & access control (Low–Medium)

- **Tests**: RBAC and least-privilege configuration.
- **Know cold**: `CREATE USER ... IDENTIFIED BY`; `CREATE ROLE`; `GRANT SELECT ON db.table TO`;
  column-level grants; `CREATE ROW POLICY`; `CREATE QUOTA`; settings profiles
  (`SETTINGS PROFILE`); `SET DEFAULT ROLE`.
- **Exam trap**: `GRANT` syntax is `GRANT <privilege> ON <scope> TO <grantee>`, not the reverse.

---

## 4. Exam strategy

### Time management

- Do a **first pass** answering what you know instantly; **flag** the rest.
- Aim for roughly **1–1.5 minutes per question** on the first pass when the exam is timed.
- Reserve the last **10–15%** of the time for flagged items and a review pass.
- For SQL questions, if a query looks long, **mentally execute it on 3 rows** rather than
  re-reading every clause.

### Common traps

- **"Automatically" / "guaranteed"**: MergeTree dedup and `SummingMergeTree` aggregation happen
  *during merges* — not guaranteed at read time. `FINAL` forces dedup at read.
- **`Nullable` in keys**: a `Nullable` column cannot be in the `ORDER BY`/primary key unless
  `allow_nullable_key = 1`. Prefer a default value over `Nullable` for key columns.
- **`LowCardinality` misuse**: great for low-unique columns, counterproductive for
  high-cardinality (e.g. `user_id`).
- **`ORDER BY` vs `PARTITION BY`**: `PARTITION BY` should be coarse (day/month); `ORDER BY`
  defines the sort key and the primary index. Over-partitioning creates too many parts.
- **JOIN memory**: default `hash` JOIN requires the right-hand table to fit in memory; know
  `partial_merge`/`grace_hash` for large joins.
- **Mutations vs deletes**: `ALTER ... DELETE` is a heavy asynchronous mutation;
  `DELETE FROM ... WHERE` is a lightweight delete (marks rows, then filters).
- **Array semantics**: `arrayJoin` expands rows; `groupArray` collects; `arrayFilter` keeps.
- **`readonly` / quotas**: a `GRANT` question is often really testing privilege scope
  (`db.table` vs `db.*` vs `*.*`).

---

## 5. Related

- [Study plan](02-study-plan.md)
- [Cheatsheet](03-cheatsheet.md)
- [Practice questions](practice-questions/README.md)
