# Architecture

> Module: 00-orientation | Difficulty: Intermediate | Study priority: High

## 1. Concept

ClickHouse's architecture has four layers you must be able to separate clearly, because exam
questions (and production incidents) usually come from mixing them up:

1. **Storage layer — table engines.** Every table has an **engine**. The engine decides *how data is
   stored, indexed, merged, and queried*. The **MergeTree family** is the workhorse: it stores data
   in **immutable, sorted "parts"** on disk and continuously merges them in the background. Other
   families (Log, Memory, Distributed, Kafka, etc.) handle specific jobs. See
   [03 — Table Engines](../03-table-engines/README.md) for depth.
2. **Data model — merge tree, parts, and the primary index.** When you `INSERT`, ClickHouse writes a
   new **part** sorted by the table's `ORDER BY` key. A **sparse primary index** over the `ORDER BY`
   key maps key ranges to **granules** (default 8192 rows). Reads are **pruned** at partition, part,
   and granule level before a single row is scanned. Background **merges** combine parts into larger
   ones; merges never reorder the `ORDER BY` key.
3. **Compute layer — vectorized / SIMD execution & the query pipeline.** A query is compiled into a
   **pipeline of processors** that pass **blocks** (column vectors) between each other. Operators are
   vectorized and use SIMD. This is distinct from storage: the engine can push filters down, but the
   fundamental speed comes from processing vectors per instruction.
4. **Topology layer — clusters, shards, replicas.** A **cluster** is a set of servers defined in
   configuration. **Sharding** splits a table's data across servers (horizontally) and is combined
   at query time by the **Distributed** engine. **Replication** keeps copies of the *same* shard on
   multiple servers for fault tolerance (via **ReplicatedMergeTree** / ClickHouse Keeper). Sharding =
   scale + parallelism; replication = redundancy + availability. They are orthogonal.

ClickHouse Cloud hides much of the topology: you get a service, a connection endpoint, and
automatic replication and scaling, but the same SQL/engine model applies.

## 2. Syntax & Key APIs

See a server's databases, engines, and parts:

```sql
SELECT name, engine FROM system.tables WHERE database = 'lab';

SELECT table, partition, name AS part_name, rows, bytes_on_disk
FROM system.parts
WHERE database = 'lab' AND table = 'don_hang' AND active;
```

Define sharding/replication intent at table level with the engine:

```sql
-- Single-node MergeTree (default for labs)
CREATE TABLE lab.don_hang (...)
ENGINE = MergeTree
ORDER BY (city, order_time);

-- Replicated variant (production / Cloud): needs keeper_path + replica name
CREATE TABLE lab.don_hang_replicated (...)
ENGINE = ReplicatedMergeTree('/clickhouse/tables/{shard}/lab/don_hang', '{replica}')
ORDER BY (city, order_time);

-- Sharded: a Distributed table fans queries out to shards
CREATE TABLE lab.don_hang_dist AS lab.don_hang
ENGINE = Distributed('my_cluster', 'lab', 'don_hang', rand());
```

Inspect the cluster topology (Cloud exposes a `default` cluster):

```sql
SELECT cluster, shard_num, replica_num, host_name, port
FROM system.clusters
ORDER BY cluster, shard_num, replica_num;
```

## 3. Worked Examples

**Example 1 — Watch parts appear and merge.** Insert some rows, then observe parts; after a short
wait, background merges reduce the part count.

```sql
INSERT INTO lab.don_hang VALUES
  (1, '2026-01-01 08:00:00', 'Ha Noi', 'Banh mi', 4, 25000),
  (2, '2026-01-01 08:30:00', 'Da Nang', 'Ca phe', 2, 35000);

SELECT name, rows, part_type FROM system.parts
WHERE database = 'lab' AND table = 'don_hang' AND active;
```

**Example 2 — Confirm granule-based pruning.** Filtering on the `ORDER BY` leading column lets
ClickHouse skip granules:

```sql
SELECT count() FROM lab.don_hang WHERE city = 'Ha Noi';
```

Use `EXPLAIN` to see how the query is planned:

```sql
EXPLAIN PLAN
SELECT city, count() FROM lab.don_hang GROUP BY city;
```

**Example 3 — See the sparse primary index.** The `PRIMARY KEY` defaults to the `ORDER BY` key:

```sql
SELECT primary_key, sorting_key FROM system.tables
WHERE database = 'lab' AND name = 'don_hang';
```

## 4. Tips & Tricks

- **Order of examination for a slow query:** parts → granules → index → pipeline. Fewer, larger
  active parts and a well-chosen `ORDER BY` usually beat any query rewrite.
- **`ORDER BY` is the single most important design decision.** It defines the sparse primary index
  and therefore which granules are skipped. Put the columns you filter/sort by most *first*.
- **Do not scan-`ORDER BY` large result sets** in ad-hoc queries; combine with `LIMIT` — ClickHouse
  can short-circuit top-N with `LIMIT`.
- Use `system.merges` to watch background merges and `system.mutations` for async mutations (see
  [Module 07](../07-data-management/README.md)).
- On Cloud, replication and sharding are managed for you; still, understand `system.clusters` and
  `system.replicas` — they show up in troubleshooting.
- **Blocks are the unit of flow.** Settings like `max_block_size` tune how many rows move per block
  per pipeline stage.

## 5. Common Pitfalls (Exam Traps)

- **Conflating sharding and replication.** Sharding = split data (different rows on different
  servers). Replication = copy data (same rows on multiple servers). A 2-shard × 2-replica cluster
  has 4 servers but only 2 distinct datasets.
- **Believing parts are mutable.** Parts are **immutable**; an `UPDATE`/`DELETE` is a **mutation**
  that rewrites affected parts asynchronously in the background.
- **Assuming merges reorder rows.** Merges preserve the `ORDER BY` ordering and only combine parts;
  changing the sort requires a new table / new `ORDER BY`.
- **Expecting the primary index to be a dense per-row index.** It is **sparse** — one index entry
  per granule (default 8192 rows), which is why it is tiny and memory-resident.
- **Thinking `Distributed` engine stores data.** It is a **logical/sharding router**; the data lives
  in the underlying per-shard tables.
- **Confusing Keeper with the storage layer.** ClickHouse Keeper (or ZooKeeper) provides
  coordination for replication, not data storage.

## 6. Hands-on Lab

**Goal:** observe the MergeTree storage model and cluster topology on the repo's Cloud service.

**Step 1 — Inspect topology.**

```sql
SELECT cluster, shard_num, replica_num, host_name, port
FROM system.clusters;
```

**Step 2 — Inspect a table's engine and keys.**

```sql
SELECT name, engine, sorting_key, primary_key, partition_key
FROM system.tables
WHERE database = 'lab' AND name = 'don_hang';
```

**Step 3 — Insert rows and watch parts.**

```sql
INSERT INTO lab.don_hang VALUES
  (3, '2026-01-01 09:00:00', 'TP HCM', 'Tra sua', 5, 45000);

SELECT name, rows, level, part_type, bytes_on_disk
FROM system.parts
WHERE database = 'lab' AND table = 'don_hang' AND active
ORDER BY level;
```

**Step 4 — Inspect the plan.**

```sql
EXPLAIN PLAN
SELECT city, sum(quantity) AS units
FROM lab.don_hang
GROUP BY city
ORDER BY units DESC;
```

**Step 5 (Python)** — run the same introspection via `clickhouse_connect`:

```python
print(client.query(
    "SELECT cluster, shard_num, replica_num FROM system.clusters"
).result_set)
```

**Deliverable:** a short note describing (a) how many shards/replicas your service exposes,
(b) the sorting key of `don_hang`, and (c) how many active parts exist after the insert.

## 7. Practice Exam Questions (with answers)

> Original, **exam-style** questions — not official exam content.

**Q1.** What is the primary purpose of the `ORDER BY` clause in a `MergeTree` table?

- A. To sort the query output at read time
- B. To define the sparse primary index used for granule-level pruning
- C. To deduplicate identical rows
- D. To compress data by column

**Answer: B.** `ORDER BY` defines the on-disk sort order and the sparse primary index; it enables
range-based granule skipping. It does not sort output (that is query-level `ORDER BY`) nor
deduplicate (that is `ReplacingMergeTree`).

**Q2.** In a 3-shard, 2-replica cluster, how many *distinct* copies of the data exist, and how many
total servers are there?

**Answer:** 3 distinct dataset shards, 6 servers total (each shard replicated twice).

**Q3.** Where does the data of a `Distributed` table live?

**Answer:** In the **underlying local tables** on each shard. The `Distributed` engine only routes
reads and writes; it stores no data itself.

**Q4.** What is a "part" and why are background merges needed?

**Answer:** A part is an **immutable**, sorted on-disk chunk of a MergeTree table produced by an
`INSERT`. Merges combine many small parts into fewer larger parts to keep read/scan overhead low and
maintain the sorted layout.

**Q5.** Which engine family provides replication support in a self-managed cluster?

**Answer:** `ReplicatedMergeTree` (and its variants), coordinated through ClickHouse Keeper/ZooKeeper.

## 8. References

- [MergeTree engine](https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/mergetree)
- [Distributed engine](https://clickhouse.com/docs/en/engines/table-engines/special/distributed)
- [system.parts](https://clickhouse.com/docs/en/operations/system-tables/parts)
- [system.clusters](https://clickhouse.com/docs/en/operations/system-tables/clusters)
- Next: [OLAP vs OLTP](03-olap-vs-oltp.md)
