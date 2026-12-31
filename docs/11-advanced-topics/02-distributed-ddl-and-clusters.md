# Distributed DDL & Clusters

> Module: 11-advanced-topics | Difficulty: advanced | Study priority: **awareness**.

## 1. Concept

A **cluster** in ClickHouse is a named topology defined in the server config under `<remote_servers>`. It lists
shards, and within each shard the replicas (host, port, user, etc.). The cluster name is what `ON CLUSTER` and
the `Distributed` engine refer to.

The **`Distributed` table engine** is a *routing layer*: it stores **no data** itself. Instead it holds:

- the cluster name,
- the local (underlying) table name,
- the **sharding key** expression,

and at query time it fans a `SELECT` out to one replica per shard and merges results locally; on `INSERT` it
splits the incoming block and writes each row to the shard chosen by the sharding key.

This is why the pattern is always:

```text
Distributed("cluster", db, local_table, sharding_key)
```

`ON CLUSTER` is the companion DDL modifier: it applies a `CREATE/ALTER/DROP` statement on **every node** of the
named cluster.

## 2. Syntax & Key APIs

Config (abridged) — a 2-shard, 1-replica-per-shard cluster:

```xml
<remote_servers>
    <my_cluster>
        <shard>
            <replica>
                <host>ch-1</host><port>9000</port>
            </replica>
        </shard>
        <shard>
            <replica>
                <host>ch-2</host><port>9000</port>
            </replica>
        </shard>
    </my_cluster>
</remote_servers>
```

Local table on each shard, then the Distributed front table:

```sql
-- Run on every node (or via ON CLUSTER)
CREATE TABLE shop.orders_local
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = MergeTree
ORDER BY (city, order_time);

-- The routing table (no data); sharding_key = city
CREATE TABLE shop.orders_dist AS shop.orders_local
ENGINE = Distributed('my_cluster', 'shop', 'orders_local', city);
```

Distributed DDL:

```sql
-- Create on all nodes of the cluster in one statement
CREATE TABLE shop.tt ON CLUSTER my_cluster (id UInt32) ENGINE = MergeTree ORDER BY id;

-- Alter / drop across the cluster
ALTER TABLE shop.orders_local ON CLUSTER my_cluster ADD COLUMN note String;
DROP TABLE shop.tt ON CLUSTER my_cluster;
```

Querying / inserting:

```sql
-- Reads fan out to all shards and merge locally
SELECT city, sum(quantity * unit_price) AS revenue
FROM shop.orders_dist
GROUP BY city ORDER BY revenue DESC;

-- Inserts are split across shards by the sharding key
INSERT INTO shop.orders_dist (order_id, order_time, city, product, quantity, unit_price)
VALUES (1, now(), 'Ha Noi', 'Banh mi', 4, 25000);

-- Query the local shard's rows directly
SELECT count() FROM shop.orders_local;
```

Distributed-aggregation settings:

| Setting | Purpose |
| --- | --- |
| `distributed_group_by_no_merge` | `1`/`2`: do not merge partial aggregations on the initiator (faster when the sharding key matches the `GROUP BY`; results stay sharded). |
| `distributed_aggregation_memory_efficient` | Reduce memory during merge of partial aggregation states. |
| `optimize_skip_unused_shards` | Skip shards that cannot contain matching rows when filtering on the sharding key. |
| `max_parallel_replicas` | Parallelise a query across replicas of a shard (with `parallel_replicas*`). |

## 3. Worked Examples

**Read-through a distributed table.** The BI/application connects to `shop.orders_dist`; it looks like a normal
table but transparently aggregates two shards:

```sql
SELECT city, count() AS orders
FROM shop.orders_dist
GROUP BY city
ORDER BY orders DESC
SETTINGS distributed_aggregation_memory_efficient = 1;
```

**Shard-aware filtering.** Because the sharding key is `city`, filtering on `city` lets ClickHouse skip shards:

```sql
SELECT * FROM shop.orders_dist
WHERE city = 'Ha Noi'
SETTINGS optimize_skip_unused_shards = 1;
```

**Global aggregation shortcut.** If the sharding key equals the `GROUP BY` key, the initiator need not merge:

```sql
SELECT city, count() FROM shop.orders_dist
GROUP BY city
SETTINGS distributed_group_by_no_merge = 1;
```

**Cluster-wide schema change.**

```sql
ALTER TABLE shop.orders_local ON CLUSTER my_cluster
  ADD COLUMN channel LowCardinality(String) DEFAULT 'web';
```

## 4. Tips & Tricks

- Always define a **local** table (MergeTree/Replicated) per shard and a **Distributed** table on top; the
  Distributed table is the stable public endpoint.
- Pick a **sharding key** with high cardinality and even distribution (`rand()`, a user id, or a column used in
  filters). `city` works as a teaching example but is low-cardinality.
- Combine with replication: make `orders_local` a `ReplicatedMergeTree` so each shard is itself HA.
- Use `ON CLUSTER` for consistent DDL; avoid manually repeating statements per node.
- `optimize_skip_unused_shards` + filtering on the sharding key is a big real-world win.
- In ClickHouse Cloud the topology/cluster is managed for you; concepts (local vs Distributed, `remote_servers`)
  still appear on the exam.

## 5. Common Pitfalls (Exam Traps)

- **Expecting `Distributed` to store data.** It never does — it routes. Truncating it affects the underlying
  tables' visibility, and `DROP` of the Distributed table does not drop the local tables.
- **`SELECT count() FROM distributed` ≠ sum of local counts in some settings** — with
  `distributed_group_by_no_merge` results are per-shard; know when merging is skipped.
- **Bad sharding key** → data skew → one shard hot. Low-cardinality keys are the usual culprit.
- **`ON CLUSTER` needs the cluster defined on every node** — if a node lacks `remote_servers`, the DDL fails
  there.
- **Inserting into the local table directly** puts rows only on that shard; insert into the Distributed table to
  route.
- **Confusing `remote_servers` (config) with the `remote()` table function** (ad-hoc cross-server queries).

## 6. Hands-on Lab

Goal: define a one-shard cluster, create a Distributed table, and route data through it.

```sql
-- 1) Local storage
CREATE TABLE shop.orders_local
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = MergeTree
ORDER BY (city, order_time);

-- 2) Distributed front table over your cluster (widgets/names vary; use your cluster name)
CREATE TABLE shop.orders_dist AS shop.orders_local
ENGINE = Distributed('<your_cluster>', 'shop', 'orders_local', city);

-- 3) Insert through the Distributed table
INSERT INTO shop.orders_dist
SELECT * FROM shop.orders;   -- seed from the don_hang lab table

-- 4) Read through the Distributed table
SELECT city, sum(quantity * unit_price) AS revenue
FROM shop.orders_dist
GROUP BY city
ORDER BY revenue DESC;

-- 5) Prove shared vs routing
SELECT count() FROM shop.orders_local;  -- rows on this shard
SELECT count() FROM shop.orders_dist;   -- rows across the cluster
```

If you have ≥2 nodes, add them to `<remote_servers>`, re-run step 1 on each, and compare the two counts.

## 7. Practice Exam Questions (with answers)

> Exam-style, original questions (not leaked exam content).

**Q1.** Does a `Distributed` table store any rows?
**Answer:** No. It is a routing layer over underlying local tables on each shard; it stores only metadata
(cluster, local table, sharding key).

**Q2.** Which engine clause performs a `CREATE TABLE` on every node of a cluster?
- A) `ON ALL`
- B) `ON CLUSTER <name>`
- C) `DISTRIBUTED`
- D) `FOREACH NODE`

**Answer: B.** `... ON CLUSTER <name>`.

**Q3.** What are the arguments to the `Distributed` engine?
**Answer:** `Distributed(cluster_name, database, local_table_name, sharding_key)`.

**Q4.** You want a `GROUP BY` to avoid merging on the initiator because the sharding key equals the group key.
Which setting?
**Answer:** `distributed_group_by_no_merge = 1`.

**Q5.** Where is a cluster topology defined?
**Answer:** In the server config under `<remote_servers>`, as a named cluster of shards and replicas.

**Q6.** What does `optimize_skip_unused_shards` do?
**Answer:** When a query filters on the sharding key, ClickHouse skips shards that cannot contain matching rows.

**Q7.** Where should application inserts go — the Distributed table or the local table?
**Answer:** The **Distributed** table, so rows are routed by the sharding key to the correct shards. Inserting
into the local table only writes to that shard.

## 8. References

- ClickHouse docs — *Distributed table engine*, *Distributed DDL* (`ON CLUSTER`), `remote_servers`.
- ClickHouse docs — `distributed_group_by_no_merge`, `distributed_aggregation_memory_efficient`,
  `optimize_skip_unused_shards`.
- Previous topic: [`01-replication-and-sharding.md`](01-replication-and-sharding.md)
- Next topic: [`03-integrations.md`](03-integrations.md)
