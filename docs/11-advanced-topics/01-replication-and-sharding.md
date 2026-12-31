# Replication & Sharding

> Module: 11-advanced-topics | Difficulty: advanced | Study priority: **awareness**.

## 1. Concept

Two orthogonal ideas scale a ClickHouse deployment:

- **Replication** = the *same* data on multiple servers (replicas) for **high availability** and read scaling.
  Every `ReplicatedMergeTree` table has a set of replicas that stay in sync.
- **Sharding** = *different* data on multiple servers (shards) for **horizontal scaling** of storage and write
  throughput. A row lives on exactly one shard, chosen by a **shard key**.

They combine: a cluster is typically *N shards × M replicas*. Sharding needs a routing layer (the `Distributed`
table engine — see [topic 02](02-distributed-ddl-and-clusters.md)); replication is a property of the storage
engine itself.

ClickHouse coordinates replication and DDL via **ClickHouse Keeper** (a purpose-built, Raft-based consensus
service, C++ ). It is a drop-in replacement for **Apache ZooKeeper**, and modern clusters use Keeper. The
`ReplicatedMergeTree` engine stores its replication metadata under a path in Keeper.

## 2. Syntax & Key APIs

```sql
-- Replicated engine: ZK/Keeper path + replica name, via macros
CREATE TABLE shop.orders
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = ReplicatedMergeTree(
    '/clickhouse/tables/{shard}/shop.orders',  -- Keeper path (shared across replicas)
    '{replica}'                                 -- this replica's identity
)
ORDER BY (city, order_time);

-- Other replicated engines follow the same two args:
--   ReplicatedReplacingMergeTree(zk, replica [, ver])
--   ReplicatedSummingMergeTree(zk, replica [, columns])
--   ReplicatedAggregatingMergeTree(zk, replica)
--   ReplicatedCollapsingMergeTree(zk, replica, sign)
```

`{shard}` and `{replica}` are **macros** resolved from the server config (`macros` section), so one DDL string
works on every node.

Cluster topology lives in `remote_servers` (see topic 02). A typical `<cluster>` lists `<shard>` groups, each
containing `<replica>` entries.

**Quorum inserts** — require the insert to be acknowledged by multiple replicas before success:

```sql
-- Require 2 of the replicas to have the data
INSERT INTO shop.orders
SETTINGS insert_quorum = 2
VALUES (1, now(), 'Ha Noi', 'Banh mi', 4, 25000);

-- Related controls
-- insert_quorum_timeout            (ms to wait before throwing)
-- insert_quorum_parallel           (degree of parallel ack, default 1)
SELECT * FROM system.settings WHERE name LIKE 'insert_quorum%';
```

Inspection tables:

```sql
SELECT database, table, is_leader, total_replicas, active_replicas, queue_size
FROM system.replicas;

SELECT database, table, replica_name, is_readonly, absolute_delay
FROM system.replicas;   -- per-replica recovery/delay info

SELECT * FROM system.clusters;   -- all defined clusters
SELECT * FROM system.zookeeper WHERE path = '/clickhouse/tables';
```

## 3. Worked Examples

**Single-node Keeper lab.** Even on one server you can exercise replication with a Keeper instance and macros in
`config.xml`:

```xml
<macros>
    <shard>01</shard>
    <replica>replica_1</replica>
</macros>
```

Then the `ReplicatedMergeTree` DDL above creates a one-replica replicated table; `system.replicas` shows
`total_replicas = 1`, `is_leader = 1`.

**Two replicas.**
On a second server with `<replica>replica_2</replica>` and the *same* `{shard}` and path, running the identical
`CREATE TABLE` gives you two replicas sharing one Keeper path — inserts to either are visible on both.

**Quorum read.** After a quorum insert, a read on another replica returns the row once acknowledged, protecting
against split-brain-ish "row missing on the leader you happened to query".

## 4. Tips & Tricks

- Always use the `{shard}` / `{replica}` macros in the Keeper path so a single CREATE script works everywhere —
  this is the single most-tested "replication hygiene" tip.
- Prefer ClickHouse Keeper over ZooKeeper for new deployments (fewer moving parts, same semantics).
- `insert_quorum` (write durability across replicas) is distinct from `select_sequential_consistency`
  (read-your-writes consistency). Know both.
- `system.replicas` is your health dashboard: `queue_size`, `absolute_delay`, `is_readonly`.
- After a replica outage (e.g. `system.replicas` shows a long `queue_size`), it catches up by replaying the
  **replication log** fetched from Keeper.

## 5. Common Pitfalls (Exam Traps)

- **Replica vs shard.** A replica has the **same** data; a shard has a **different** slice. Replicas ≠ more
  storage; shards ≠ HA by themselves (a 1-replica shard has no failover).
- **`Distributed` is not replication.** Replication is a storage-engine property; `Distributed` is a routing
  table. Mixing the two up is the classic trap.
- **Quorum without enough replicas.** `insert_quorum = 2` on a 1-replica cluster can never succeed — it will
  time out (or error).
- **Forgetting macros.** Hard-coding a replica name in DDL breaks on other nodes.
- **Keeper/ZooKeeper path collisions.** Two tables sharing a path corrupt each other's metadata.
- **Deleting a replica's local data** does not remove it from Keeper; the replica rejoins and re-syncs.

## 6. Hands-on Lab

Goal: create a replicated table and observe replication metadata.

```sql
-- 1) Replicated table (works on 1 node with Keeper + macros, or on a real cluster)
CREATE TABLE shop.orders_replicated
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = ReplicatedMergeTree('/clickhouse/tables/{shard}/shop.orders_replicated', '{replica}')
ORDER BY (city, order_time);

-- 2) Insert with quorum (use quorum=1 on a single node)
INSERT INTO shop.orders_replicated
SETTINGS insert_quorum = 1
SELECT * FROM shop.orders;   -- seed from the earlier lab table

-- 3) Inspect replication health
SELECT database, table, is_leader, total_replicas, active_replicas, queue_size
FROM system.replicas
WHERE table = 'orders_replicated';

SELECT * FROM system.clusters;
```

If you run a two-node cluster, repeat step 1 on the second node (same path/`{shard}`, different `{replica}`) and
verify both see the inserted rows.

## 7. Practice Exam Questions (with answers)

> Exam-style, original questions (not leaked exam content).

**Q1.** What is the difference between a replica and a shard?
**Answer:** A **replica** holds a copy of the *same* data (availability/read scale); a **shard** holds a
*different* subset of data (horizontal scale). A cluster is usually N shards × M replicas.

**Q2.** Which service coordinates replication and DDL in modern ClickHouse, replacing ZooKeeper?
**Answer:** **ClickHouse Keeper** (Raft-based, ZooKeeper-compatible).

**Q3.** What are the two first arguments to `ReplicatedMergeTree`?
**Answer:** The Keeper/ZooKeeper **path** (shared by replicas, usually using the `{shard}` macro) and the
**replica name** (usually the `{replica}` macro).

**Q4.** What does `insert_quorum = 2` require?
- A) Two shards write the row
- B) Two replicas acknowledge the insert before it returns success
- C) The query runs twice
- D) ClickHouse Keeper has 2 nodes

**Answer: B.** Quorum inserts wait for the specified number of replicas to persist the block.

**Q5.** Which system table shows replication delay and queue size per replica?
**Answer:** `system.replicas`.

**Q6.** True/False: Replicating a table also shards it.
**Answer: False.** Replication and sharding are independent; replication copies the same data, it does not split it.

**Q7.** Why use `{shard}` / `{replica}` macros instead of literal values in the Keeper path?
**Answer:** So one `CREATE TABLE` statement is valid on every node — the server substitutes each node's own
shard/replica identity, avoiding hard-coded, node-specific DDL.

## 8. References

- ClickHouse docs — *Replication*, *Data replication*, `ReplicatedMergeTree`, *ClickHouse Keeper*.
- ClickHouse docs — `system.replicas`, `system.clusters`, *Quorum inserts* (`insert_quorum`).
- Next topic: [`02-distributed-ddl-and-clusters.md`](02-distributed-ddl-and-clusters.md)
- Module index: [`README.md`](README.md)
