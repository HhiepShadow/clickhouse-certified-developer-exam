# ClickHouse Cheatsheet — 4-page condensed reference

> Dense, high-signal reference for revision and last-minute review. Not a tutorial — see the
> topic folders under `docs/` for explanations.

---

## 1. Data types

| Category | Types | Notes |
| --- | --- | --- |
| Integers | `UInt8/16/32/64/128/256`, `Int8/16/32/64/128/256` | Prefer the smallest that fits; unsigned when never negative |
| Floats | `Float32`, `Float64` | Lossy; never use for money |
| Decimals | `Decimal32(S)`, `Decimal64(S)`, `Decimal128(S)`, `Decimal256(S)` | Exact; `Decimal(P,S)` = precision/scale |
| Boolean | `Bool` | Stores `true`/`false` (UInt8 under the hood) |
| Strings | `String`, `FixedString(N)` | `FixedString` for exactly-N bytes (e.g. country codes) |
| Dates/times | `Date`, `Date32`, `DateTime`, `DateTime64(P)`, `Time`, `Time64` | `DateTime('UTC')` carries a time zone |
| Enums | `Enum8('a'=1,'b'=2)`, `Enum16(...)` | Named, ordered constants; compact storage |
| Composite | `Array(T)`, `Map(K,V)`, `Tuple(...)`, `Nested(...)` | `Map` needs `allow_experimental_map_type` on old versions |
| Special | `UUID`, `IPv4`, `IPv6`, `JSON`, `Object('json')`, `AggregateFunction(...)`, `SimpleAggregateFunction(...)`, `Nothing` | `AggregateFunction` stores aggregation states |
| Wrappers | `Nullable(T)`, `LowCardinality(T)` | Semantics, not storage: see below |

**Nullable** — adds a separate null map; slower; **cannot** be in `ORDER BY`/primary key unless
`allow_nullable_key = 1`. Prefer a sentinel/default value for key columns.

```sql
CREATE TABLE t (a UInt32, b Nullable(String)) ENGINE = MergeTree ORDER BY a;
```

**LowCardinality** — dictionary-encodes a column. Great for few-unique columns
(`city`, `product`); wasteful for high-cardinality (`user_id`).

**Casting**: `toUInt32(x)`, `toDate(x)`, `toDateTime64(x,3)`, `CAST(x AS T)`, `x::T`.

---

## 2. Table engine syntax

```sql
-- Workhorse
CREATE TABLE t (
  id UInt32,
  d  Date,
  v  Decimal64(2)
) ENGINE = MergeTree
PARTITION BY toYYYYMM(d)
ORDER BY (d, id)
SETTINGS index_granularity = 8192;
```

| Engine | Purpose | Key point |
| --- | --- | --- |
| `MergeTree` | Append-only column store | Default engine |
| `ReplacingMergeTree([ver])` | Dedup by sorting key | Dedup **during merges**, not guaranteed on read; use `FINAL` |
| `SummingMergeTree([cols])` | Pre-sum non-key numeric cols | Sums at merge; partial sums until then |
| `AggregatingMergeTree` | Store aggregate states | Pair with `-State`/`-Merge` |
| `CollapsingMergeTree(sign)` | Cancel row pairs | `sign` ∈ {1,-1} |
| `VersionedCollapsingMergeTree(sign, ver)` | Collapse out-of-order | Needs a version column |
| `Replicated*` | Replicated variants | Require Keeper/ZooKeeper |
| `Distributed` | Shard fan-out | Reads across shards |
| `Kafka` | Consume a topic | Pair with MV → MergeTree |
| `Log`/`TinyLog`/`StripeLog` | Small append-only | No primary index |
| `Memory` | RAM-only | Ephemeral |
| `Null` | Discard rows | For pipelines |
| `Buffer` | Write buffer | Behind MergeTree/Log |

---

## 3. Keys: ORDER BY / PARTITION BY

- `PARTITION BY` — **coarse physical grouping** (e.g. `toYYYYMM(d)`). Too fine → too many parts.
- `ORDER BY` — **sort key inside each partition**; defines the **sparse primary index**.
  Put the most-filtered columns first; `(a, b)` sorts by `a` then `b`.
- `PRIMARY KEY` — optional; if omitted, defaults to `ORDER BY`. Must be a prefix of `ORDER BY`.

```sql
ORDER BY (tenant_id, event_date, event_type)
PARTITION BY toYYYYMM(event_date)
```

*Exam trap*: `PARTITION BY toDate(ts)` (daily) on high volume → thousands of tiny parts.

---

## 4. Common functions by category

| Category | Examples |
| --- | --- |
| Arithmetic | `round`, `floor`, `ceil`, `abs`, `gcd`, `exp`, `log` |
| Type | `toUInt32`, `toDate`, `toDateTime`, `cast`, `accurateCastOrNull` |
| String | `length`, `lower`, `upper`, `substring`, `concat`, `splitByChar`, `replaceAll`, `startsWith`, `match`, `extract` |
| Date/time | `toYear`, `toMonth`, `toStartOfDay/Month/Week`, `dateDiff`, `date_trunc`, `now`, `today` |
| Conditional | `if`, `multiIf`, `ifNull`, `coalesce`, `nullIf`, `greatest`, `least` |
| Null handling | `isNull`, `assumeNotNull`, `toNullable`, `ifNull` |
| Array | `arrayJoin`, `arrayMap`, `arrayFilter`, `arraySum`, `arraySort`, `arrayDistinct`, `has`, `indexOf`, `length` |
| Map | `mapKeys`, `mapValues`, `mapContains` |
| Aggregate | `count`, `sum`, `avg`, `min`, `max`, `uniq`, `uniqExact`, `groupArray`, `groupUniqArray`, `topK`, `quantile`,
  `argMin`, `argMax`, `median`, `stddevPop` |
| Combinators | `-If`, `-Array`, `-State`, `-Merge`, `-MergeState`, `-ForEach`, `-OrNull`, `-OrDefault`, `-Distinct` |
| Hashing/UUID | `cityHash64`, `sipHash64`, `MD5`, `SHA256`, `generateUUIDv4` |

```sql
SELECT countIf(status = 'error'), sumIf(bytes, is_mobile) FROM logs;
SELECT uniqExact(user_id), topK(5)(url) FROM hits;
```

---

## 5. JOINs

```sql
SELECT ... FROM a
[INNER|LEFT|RIGHT|FULL] JOIN b ON a.k = b.k
```

| Type | Returns |
| --- | --- |
| `INNER` (`JOIN`) | Matching rows only |
| `LEFT` / `RIGHT` | All from left / right, `NULL`/defaults for misses |
| `FULL` | All from both |
| `CROSS` | Cartesian product |
| `ANY` | First match from right (fast, non-strict) |
| `ASOF` | Nearest match by ordered key |
| `SEMI` / `ANTI` | Rows with / without a match (left side columns only) |

Algorithms (`join_algorithm` setting): `hash` (default, right table in memory), `partial_merge`,
`grace_hash`, `full_sorting_merge`, `direct`, `auto`. Use `GLOBAL JOIN` with `Distributed` to
avoid re-fetching the right table per shard.

---

## 6. Window functions

```sql
SELECT ts, v,
       ROW_NUMBER() OVER (PARTITION BY k ORDER BY ts) AS rn,
       SUM(v)       OVER (PARTITION BY k ORDER BY ts ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running
FROM t;
```

Functions: `ROW_NUMBER`, `RANK`, `DENSE_RANK`, `NTILE`, `LAG`/`LEAD`, `FIRST_VALUE`,
`LAST_VALUE`, and any aggregate `OVER (...)`. Frame: `ROWS`/`RANGE` with
`UNBOUNDED PRECEDING` / `CURRENT ROW` / `n FOLLOWING`.

---

## 7. Aggregation modifiers

```sql
GROUP BY x WITH ROLLUP     -- subtotals + grand total
GROUP BY x WITH CUBE       -- all combinations
GROUP BY x WITH TOTALS     -- extra grand-total row
GROUP BY x WITH TOTALS HAVING ...  -- filter applies to totals too
```

---

## 8. System tables

| Table | Use |
| --- | --- |
| `system.tables`, `system.columns`, `system.databases` | Schema inventory |
| `system.parts` | Parts per table (rows, bytes, active flag) |
| `system.merges` | In-progress merges |
| `system.mutations` | Mutation status/errors |
| `system.processes` | Currently running queries |
| `system.query_log` | Finished queries, timings, errors |
| `system.replicas`, `system.replication_queue` | Replication health |
| `system.metrics`, `system.events`, `system.asynchronous_metrics` | Server counters |
| `system.dictionaries` | Dictionary status |
| `system.settings` | Available settings |
| `system.clusters` | Cluster topology |

```sql
SELECT table, count() parts, sum(rows) rows
FROM system.parts WHERE active AND database='default'
GROUP BY table;
```

---

## 9. Important settings

| Setting | Effect |
| --- | --- |
| `max_threads` | Query parallelism |
| `max_memory_usage` / `max_memory_usage_for_user` | Memory caps |
| `max_block_size` | Processing block size |
| `max_insert_block_size` / `min_insert_block_size_rows` | Batches rows into parts on insert |
| `max_execution_time` | Query timeout (seconds) |
| `max_rows_to_read` / `max_bytes_to_read` | Read limits (`*_to_read_overflow_mode`) |
| `join_algorithm` | JOIN strategy |
| `optimize_read_in_order` | Use `ORDER BY` to avoid sorting |
| `optimize_aggregation_in_order` | Stream aggregation in sort order |
| `allow_nullable_key` | Permit `Nullable` in key |
| `readonly` | Block writes |
| `mutations_sync` | Wait for mutations (0/1/2) |
| `insert_quorum` | Replicated-insert durability |
| `async_insert` | Batch small inserts server-side |
| `send_logs_level` | Client log verbosity |

---

## 10. RBAC & access control

```sql
CREATE USER alice IDENTIFIED BY '<password>';           -- or IDENTIFIED WITH sha256_password
CREATE ROLE analyst;
GRANT SELECT ON analytics.events TO analyst;
GRANT SELECT(customer_id, amount) ON analytics.orders TO analyst;  -- column-level
GRANT analyst TO alice;
SET DEFAULT ROLE analyst TO alice;

CREATE ROW POLICY p ON analytics.events FOR SELECT USING tenant_id = 1 TO analyst;
CREATE QUOTA q FOR INTERVAL 1 hour MAX queries = 100 TO analyst;
REVOKE SELECT ON analytics.events FROM analyst;
```

- `GRANT <privilege> ON <scope> TO <grantee>` — order matters.
- `scope`: `db.table`, `db.*`, `*.*`.
- `SHOW GRANTS FOR alice;` — audit effective privileges.

---

## 11. Ingestion formats & commands

| Format | Notes |
| --- | --- |
| `Values` | Inline `(...)` rows; default for `INSERT ... VALUES` |
| `CSV` / `CSVWithNames` | Comma-separated; `WithNames` uses a header |
| `TSV` / `TSVWithNames` | Tab-separated |
| `JSON` / `JSONEachRow` / `JSONCompactEachRow` / `JSONAsString` | `JSONEachRow` = one object per line |
| `Parquet` / `ORC` / `Avro` | Columnar/binary |
| `Native` | Fastest ClickHouse↔ClickHouse |
| `RowBinary` | Compact row format |

```sql
INSERT INTO t FORMAT JSONEachRow
{"id":1,"v":10.5}
{"id":2,"v":20.0};

-- Bulk load from a file
clickhouse-client --query "INSERT INTO t FORMAT CSV" < data.csv
-- Local file, no server
clickhouse-local --query "SELECT count() FROM file('data.parquet')"
```

---

## 12. Management quick commands

```sql
ALTER TABLE t UPDATE v = 0 WHERE d < '2020-01-01';   -- mutation (heavy, async)
DELETE FROM t WHERE id = 5;                          -- lightweight delete
ALTER TABLE t DELETE WHERE id = 5;                   -- mutation delete
ALTER TABLE t MODIFY TTL d + INTERVAL 30 DAY;        -- expiry
OPTIMIZE TABLE t FINAL;                              -- force merge/dedup
ALTER TABLE t ADD COLUMN extra UInt8 DEFAULT 0;
ALTER TABLE t MODIFY COLUMN v CODEC(ZSTD(3));
ALTER TABLE t ADD INDEX idx v TYPE minmax GRANULARITY 4;
```

*Remember*: `ALTER ... UPDATE/DELETE` rewrites parts asynchronously; check `system.mutations`.
