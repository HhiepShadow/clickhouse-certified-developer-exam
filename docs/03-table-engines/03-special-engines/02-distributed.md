# Distributed

> For `ccd_lab.orders`, first load the CSV with [Cloud lab 01](../../cloud/README.md). For self-managed engines, run the load against the local server instead. Check [Cloud compatibility](https://clickhouse.com/docs/cloud/reference/cloud-compatibility) before choosing an engine.

> Module: 03-table-engines | Difficulty: Intermediate | Study priority: High

## 1. Concept

The `Distributed` engine is a **logical layer over a cluster**. It is the single most misunderstood
engine on the exam, so memorise this first:

> **A `Distributed` table stores NO data of its own.** It only knows *which shards* to contact and
> *how to route* reads and writes to the local tables (`db.table`) that actually hold the rows.

Responsibilities:

- **Writes**: each `INSERT` is split into blocks and routed to shards according to the
  **sharding key**. With no sharding key, blocks are distributed round-robin.
- **Reads**: the query is sent to **all** shards, executed **in parallel**, and the aggregated
  result is merged on the initiator (the `Distributed` table's node).
- **Local table requirement**: every node must already have the underlying table
  (same name) — usually a `ReplicatedMergeTree` (or a `MergeTree` on single-node setups).

`Distributed` vs `Replicated` (classic exam trap):

| | Replicates data? | Shards data? | Stores data? |
| --- | --- | --- | --- |
| `ReplicatedMergeTree` | Yes (copies per shard) | No | Yes |
| `Distributed` | No | Yes (routes per key) | **No** |

They are complementary: you replicate each shard's table, then put a `Distributed` table on top.

## 2. Syntax & Key APIs

```sql
ENGINE = Distributed(cluster, database, table [, sharding_key [, policy_name]])
```

- `cluster` — a name from `<remote_servers>` in the server config (e.g. `default`, `my_cluster`).
- `database`, `table` — the **local** table on each shard that holds the data.
- `sharding_key` — an expression deciding the shard (e.g. `rand()`, `city`, `userId`). If omitted,
  writes go round-robin across shards.
- Do **not** put a sharding key inside the `Distributed` table's own `SETTINGS`/key columns; it is an
  engine argument.

Inspect the cluster:

```sql
SELECT cluster, shard_num, replica_num, host_name, port, is_local
FROM system.clusters;

-- Force local-only execution (read from this node's shards)
SELECT ... FROM dist_table SETTINGS prefer_localhost_replica = 1;
```

## 3. Worked Examples

### 3.1 Local tables + a Distributed table

Every shard needs the same local table:

```sql
CREATE TABLE orders_local
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(order_time)
ORDER BY (city, order_time);
```

On top of it, the `Distributed` front end (same schema — `Distributed` mirrors the underlying
columns, or you can omit columns and let it infer from the underlying table):

```sql
CREATE TABLE orders_dist AS orders_local
ENGINE = Distributed('default', currentDatabase(), orders_local, city);
```

Writes (routed by `city`) and parallel reads:

```sql
-- Routed to shards by `city`
INSERT INTO orders_dist
SELECT * FROM ccd_lab.orders;

-- Aggregate across all shards, in parallel
SELECT city, sum(quantity * unit_price) AS revenue
FROM orders_dist
GROUP BY city
ORDER BY revenue DESC;
```

### 3.2 On ClickHouse Cloud (no self-managed cluster)

Cloud exposes its own compute replicas; you typically query the tables directly. The `Distributed`
concept still matters for the exam and for `remote()`/`cluster()` table functions:

```sql
-- Read from a remote node
SELECT count() FROM remote('host:9000', 'db', 'orders_local', 'user', 'password');
```

## 4. Tips & Tricks

- Choose a **high-cardinality, evenly distributed** sharding key to avoid hotspots; `rand()` is the
  safe default for even spread.
- Prefer a key that also **co-locates** data you JOIN or GROUP BY (e.g. shard by `city` if you always
  analyse per city).
- Query the `Distributed` table for global results; query the **local** table if you want only this
  shard's data.
- `JOIN` across a `Distributed` table can be expensive — ClickHouse may need to shuffle or send the
  whole right side to all shards.
- Use `group_by_overflow_mode`/`max_*` settings to bound huge distributed aggregations.

## 5. Common Pitfalls (Exam Traps)

- **"Distributed stores a copy of the data."** False — it stores **nothing**; the local tables do.
- **"Distributed replicates."** False — replication is a property of `Replicated*MergeTree`.
- **Forgetting to create the local table** on every node. The `Distributed` table will error or
  return partial data.
- **A sharding key is not a partition/sort key.** It is an engine argument; it does not affect the
  local table's `ORDER BY`.
- **`INSERT` without a sharding key** distributes round-robin, so a given key can land on **any**
  shard (relevant if you assumed co-location).
- **`SELECT` is not automatically local.** Unless you set `prefer_localhost_replica` or query the
  local table, readers hit all shards.
- **`Distributed` ≠ "faster".** For small data on one node it just adds network hops.

## 6. Hands-on Lab (conceptual)

On a single node you cannot fully shard, but you can exercise the mechanics:

1. Create `orders_local` and `orders_dist` as above using the built-in `default` cluster (a
   single-shard, single-replica cluster on most setups).
2. Insert `don_hang.csv` through `orders_dist` and confirm the rows arrive in `orders_local`.
3. Query `system.clusters` and identify shard/replica counts.
4. Compare `SELECT count() FROM orders_dist` with `SELECT count() FROM orders_local`.
5. Explain what changes if the cluster had 3 shards.

```python
import clickhouse_connect, os
from dotenv import load_dotenv
load_dotenv()
c = clickhouse_connect.get_client(host=os.getenv("HOST"),
    user=os.getenv("USER_NAME"), password=os.getenv("PASSWORD"), secure=True)

print(c.query("SELECT cluster, shard_num, replica_num, is_local FROM system.clusters").result_set)
# On Cloud, `default` is usually a single replica; the Distributed concept still applies.
```

## 7. Practice Exam Questions (with answers)

> **Original, exam-style questions** — not leaked or official content.

**Q1.** Does a `Distributed` table store data?
**A.** No — it is a routing layer; data lives in the local tables on each shard.

**Q2.** What is the role of the sharding key?
**A.** It decides which shard receives each inserted block. Without it, blocks are distributed
round-robin.

**Q3.** How is a read against a `Distributed` table executed?
**A.** The query is sent to all shards, run in parallel, and the partial results are merged on the
initiating node.

**Q4.** `Distributed` vs `ReplicatedMergeTree` — which provides redundancy?
**A.** `ReplicatedMergeTree` provides redundancy (replicas of the same data). `Distributed` provides
sharding/routing, not redundancy.

**Q5.** What must exist on every node for a `Distributed` table to work?
**A.** The underlying local table with the same database and table name.

**Q6.** You `INSERT` into a `Distributed` table with a sharding key `city`. Where does a
`city = 'Ha Noi'` row go?
**A.** To the single shard that the hash of `'Ha Noi'` maps to (all rows for that city land on the
same shard — good for co-location).

**Q7.** What does `INSERT` without a sharding key do?
**A.** It spreads blocks round-robin across shards, so equal keys are **not** co-located.

## 8. References

- ClickHouse docs — Distributed engine: <https://clickhouse.com/docs/en/engines/table-engines/special/distributed>
- ClickHouse docs — `system.clusters`: <https://clickhouse.com/docs/en/operations/system-tables/clusters>
- ClickHouse docs — data replication & sharding: <https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/replication>
- Next: [03-dictionary-engine](03-dictionary-engine.md)
