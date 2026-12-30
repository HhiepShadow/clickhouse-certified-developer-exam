# Practice Bank 02 — Table Engines

> 10 **original, exam-style** questions (not real exam content). Topics: MergeTree family
> semantics and engine selection.
> Cover the answer, attempt it, then compare.

---

### Q1. Which engine best suits an event stream where late/duplicate records for the same key
should be resolved by keeping the newest version?

A. `MergeTree`
B. `ReplacingMergeTree(version)`
C. `SummingMergeTree`
D. `Log`

**Answer:** **B. `ReplacingMergeTree(version)`.** With an optional `version` column, when rows
share the sorting key, the row with the **higher version** is kept during merges (on equal
version, the last-inserted wins). Important: deduplication happens only **during background
merges** — until then, duplicates remain visible; use `FINAL` (or `GROUP BY`/`argMax`) for a
guaranteed deduplicated read.

---

### Q2. Which engine is designed to keep **pre-aggregated** partial sums of specified columns?

A. `AggregatingMergeTree`
B. `SummingMergeTree`
C. `ReplacingMergeTree`
D. `CollapsingMergeTree`

**Answer:** **B. `SummingMergeTree`.** It sums all numeric columns **not** in the sorting key
during merges, collapsing rows with identical keys. Caveat: only parts of the rows that have been
merged are summed, so a query must still `sum()` + `GROUP BY` for correct totals.
`AggregatingMergeTree` is the more general variant that stores arbitrary aggregate *states*.

---

### Q3. You need to store arbitrary aggregate states (e.g. quantiles, uniq) so that results
merge correctly across parts and shards. Which engine and function pattern do you use?

A. `SummingMergeTree` + `sum()`
B. `AggregatingMergeTree` + `-State` on write / `-Merge` on read
C. `MergeTree` + `GROUP BY`
D. `ReplacingMergeTree` + `argMax`

**Answer:** **B. `AggregatingMergeTree`** stores `AggregateFunction` states in columns. You write
with aggregate `-State` functions (e.g. `quantileState(0.9)(x)`) and read with `-Merge`
functions (`quantileMerge(0.9)(state)`), so states from different parts/shards combine correctly.
Typically populated via a `MATERIALIZED VIEW`.

---

### Q4. `CollapsingMergeTree` requires a second column of what kind, and what does it do?

A. A version `UInt64`; orders rows
B. A `sign` column (`Int8`, +1/-1); pairs of +1/-1 rows cancel out at merge
C. A TTL expression; expires rows
D. A partition key; splits data

**Answer:** **B. A `sign` column.** One row with `sign = 1` (insert) and a later row with
`sign = -1` (cancel) with the same sorting key collapse to nothing during merges. Because it
requires inserts in strict `+1` then `-1` order, use `VersionedCollapsingMergeTree(sign, version)`
when updates can arrive out of order — the `version` column disambiguates.

---

### Q5. What is the key difference between `MergeTree` and `ReplicatedMergeTree`?

A. `ReplicatedMergeTree` is faster on a single node
B. `ReplicatedMergeTree` replicates data across replicas using ClickHouse Keeper/ZooKeeper
C. `ReplicatedMergeTree` stores data in memory
D. There is no difference

**Answer:** **B.** `Replicated*` engines keep multiple replicas consistent through
Keeper/ZooKeeper coordination (`{shard}`/`{replica}` macros in the path). All replicas are
read-writable and also usable for failover. On a single node there is no benefit; the point is
high availability and horizontal read scaling.

---

### Q6. Which engine should you use to **fan out reads across multiple shards** in a cluster?

A. `MergeTree`
B. `Distributed`
C. `Buffer`
D. `Kafka`

**Answer:** **B. `Distributed`.** The `Distributed` engine is a thin layer that routes reads and
writes to a cluster's shards (per the `remote_servers` config or a named cluster). It stores no
data itself. `GLOBAL JOIN` is often required with `Distributed` to avoid re-sending the right-hand
table to every shard.

---

### Q7. (Short answer) Describe the canonical ClickHouse Kafka ingestion pipeline.

**Answer:** Define a table with `ENGINE = Kafka` pointing at the broker/topic (consumer group,
format), then attach a **`MATERIALIZED VIEW`** that reads from the Kafka table and `INSERT`s the
parsed rows into a destination `MergeTree` table. The Kafka table itself is a queue and does not
persist data — the MV both transforms and stores. This decouples ingestion rate from query
performance and lets you parse JSON/CSV and enrich rows in flight.

---

### Q8. When is it appropriate to use `Log` / `TinyLog` / `StripeLog` instead of `MergeTree`?

A. Always — they are faster than MergeTree
B. For small, append-only, temporary/staging tables where you don't need indexing or merges
C. For large analytical tables
D. Only in ClickHouse Cloud

**Answer:** **B.** The Log-family engines write each insert as a separate file, hold no primary
index, and do no background merging. They are simple and fast for **small** tables (configs,
staging, one-off data) but are unsuitable for large tables where filtering, sorting, and
concurrency matter. `TinyLog` is the simplest; `StripeLog` uses fewer file descriptors; `Log` is
the most capable of the three.

---

### Q9. (Short answer) Why does `SummingMergeTree` **not** guarantee that a plain `SELECT`
returns the fully collapsed result, and how should you query such a table?

**Answer:** Summing happens only when ClickHouse performs a **background merge**, and merges are
asynchronous and partial. Between merges, multiple rows with the same sorting key can coexist, so
a plain `SELECT` may show unsummed rows. Always query with an explicit aggregation over the
non-key columns — e.g. `SELECT key, sum(value) FROM t GROUP BY key` — or use `OPTIMIZE ... FINAL`
where freshness is not critical. Never rely on the stored representation being collapsed.

---

### Q10. (Short answer) A teammate put a `Memory` engine table into their design for a large
analytics workload. Explain why it is a bad fit and what to use instead.

**Answer:** `Memory` stores everything in RAM with no persistence and no disk spilling, so it is
lost on restart and limited by available memory — unusable for a large analytics table. It is
intended for small, ephemeral lookup sets (tens of thousands of rows). For persistent, scalable
analytics use `MergeTree` (or `ReplicatedMergeTree`). If you need RAM-speed lookups for a small
dimension, prefer a dictionary rather than a `Memory` table.

---

## Answer key summary

| Q | Answer |
| --- | --- |
| 1 | B — `ReplacingMergeTree(version)`, dedup at merge |
| 2 | B — `SummingMergeTree` sums non-key numerics |
| 3 | B — `AggregatingMergeTree` + `-State`/`-Merge` |
| 4 | B — `sign` column (+1/-1) collapses pairs |
| 5 | B — replication via Keeper/ZooKeeper |
| 6 | B — `Distributed` fans out across shards |
| 7 | Kafka → MaterializedView → MergeTree |
| 8 | B — small append-only staging tables |
| 9 | Merges are async/partial; always `GROUP BY`/`sum()` on read |
| 10 | `Memory` is RAM-only/ephemeral; use MergeTree/dictionary |

---

[← Data modeling](01-data-modeling.md) · [Next: Querying →](03-querying.md)
