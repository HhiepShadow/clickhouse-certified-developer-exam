# Query Execution Pipeline

> Module: 08-internals-and-optimization | Difficulty: Advanced | Study priority: Medium

## 1. Concept

ClickHouse executes a query as a **pipeline of processors** connected by queues. Each processor transforms a stream of **blocks** (column-vector batches), and the engine runs as many processors in parallel as `max_threads` allows.

The conceptual stages of a read query:

1. **Reading** — one (or more) `MergeTree` reader processors per part/granule range, emitting blocks. Reading is *vectorized*: operations act on whole columns of a block, not on single rows, which is a key performance advantage over row-at-a-time engines.
2. **Filtering** — predicates are applied. `PREWHERE` is applied **earlier** than `WHERE`: it reads only the columns needed for the `PREWHERE` expression, filters rows, then reads the remaining columns only for surviving rows. This drastically cuts I/O when a cheap filter is highly selective.
3. **Aggregation** — the `Aggregating` processor builds partial aggregate states in parallel (per thread), then a final `MergingAggregated` step combines partial states.
4. **Merge / finalize** — sort-merge of `ORDER BY` output, `LIMIT`, and any final merging of aggregate states.

Blocks default to `max_block_size` = **65 536** rows. Parallelism knobs: `max_threads`, and on distributed/Cloud setups **parallel replicas** let one query read the same data from several replicas at once.

## 2. Syntax & Key APIs

```sql
-- Force the filter to run BEFORE reading other columns.
SELECT city, sum(quantity)
FROM don_hang
PREWHERE city = 'Ha Noi'        -- cheap, selective predicate read first
WHERE unit_price > 30000
GROUP BY city;

-- Inspect the processor pipeline.
EXPLAIN PIPELINE
SELECT city, sum(quantity) FROM don_hang GROUP BY city;
```

```sql
-- Cap concurrency for this query.
SELECT count() FROM don_hang SETTINGS max_threads = 4;

-- Session-wide defaults.
SET max_threads = 8;
SET max_block_size = 65536;
```

```sql
-- Current parallelism knobs.
SELECT name, value, changed, description
FROM system.settings
WHERE name IN ('max_threads','max_block_size','max_insert_threads',
               'prefer_column_name_to_alias','optimize_read_in_order',
               'max_threads_for_indexes','parallel_replicas_count')
ORDER BY name;
```

## 3. Worked Examples

### 3.1 See the pipeline

```sql
EXPLAIN PIPELINE
SELECT city, count() AS orders, sum(quantity) AS units
FROM don_hang
GROUP BY city
ORDER BY orders DESC
LIMIT 3;
```

Typical output lists stages such as `ReadFromMergeTree → Filter → Aggregating → ... → Limit`. Read it top-down: **where** columns are read, **where** rows are filtered, **where** they are aggregated.

### 3.2 PREWHERE vs WHERE cost

```sql
-- Baseline: WHERE only — must read unit_price for every row.
SELECT count() FROM don_hang WHERE city = 'Ha Noi' AND unit_price > 30000;

-- Better: PREWHERE city first (read fewer rows before touching unit_price).
SELECT count() FROM don_hang PREWHERE city = 'Ha Noi' WHERE unit_price > 30000;
```

Compare `read_bytes` for both in `system.query_log` (see [04-profiling-and-performance.md](04-profiling-and-performance.md)). ClickHouse can auto-move predicates to `PREWHERE`, but being explicit is exam-friendly.

### 3.3 Thread fan-out

```sql
-- Heavy query: process the whole numbers range.
SELECT count() FROM numbers_mt(1_000_000_000) SETTINGS max_threads = 8;
SELECT count() FROM numbers_mt(1_000_000_000) SETTINGS max_threads = 2;
```

Wall-clock time shrinks as `max_threads` grows (until cores/IO saturate). `numbers_mt` (vs `numbers`) is itself a multi-threaded generator.

### 3.4 Parallel replicas (awareness)

On a cluster with `enable_parallel_replicas`, one query can split reading across replicas:

```sql
-- Available in cluster/Cloud with parallel replicas enabled.
SET enable_parallel_replicas = 1;
SELECT count() FROM don_hang;
```

The setting names and support status evolve; treat this as *awareness* for the exam, not a core requirement.

## 4. Tips & Tricks

- **Move selective predicates to `PREWHERE`** (or rely on auto-`PREWHERE`) to cut the bytes read before other columns.
- **`max_threads` is usually best at CPU-core count.** Setting it far above cores adds overhead; setting it to `1` serialises the pipeline (useful for benchmarking single-thread cost).
- **`optimize_read_in_order`** avoids an explicit sort when `ORDER BY` matches the table's sort key (e.g. `ORDER BY order_time LIMIT 10`).
- **Vectorized blocks are why column order matters.** Reading two small columns is far cheaper than reading one wide string column.
- **Aggregation is two-phase**: partial states in parallel, then a merge. This is why `sum`/`count` scale linearly with threads.

## 5. Common Pitfalls (Exam Traps)

- **Thinking `PREWHERE` and `WHERE` are interchangeable.** They filter *the same logical result*, but `PREWHERE` changes *when* columns are read — that is the whole point.
- **Assuming more `max_threads` is always faster.** Beyond core count it can hurt; tiny tables see no gain.
- **Confusing `PREWHERE` with an index.** It is a read-order optimization, not a skip structure; without a selective predicate it does nothing.
- **Believing blocks are row-by-row.** Execution is **vectorized over columns**; per-row logic only appears inside function implementations.
- **Forgetting `LIMIT` interacts with parallelism** — with `optimize_read_in_order` and a small `LIMIT`, ClickHouse may stop reading early; without it, the sort must complete first.

## 6. Hands-on Lab

Goal: compare pipeline settings on `don_hang`.

```python
# lab_08_03.py — requires clickhouse_connect and .env.
import os, time, clickhouse_connect
from dotenv import load_dotenv
load_dotenv()

client = clickhouse_connect.get_client(
    host=os.getenv("HOST"), user=os.getenv("USER_NAME"),
    password=os.getenv("PASSWORD"), secure=True,
)

Q = ("SELECT city, count(), sum(quantity) FROM don_hang "
     "PREWHERE city = 'Ha Noi' GROUP BY city")

# 1. Show the processor pipeline.
print("\n".join(r[0] for r in
      client.query("EXPLAIN PIPELINE " + Q).result_set))

# 2. Time the query at two thread counts.
for threads in (1, 8):
    t0 = time.time()
    client.query(Q + f" SETTINGS max_threads = {threads}")
    print(f"max_threads={threads}: {time.time()-t0:.3f}s")

# 3. Confirm max_threads is applied per query.
print(client.query("SELECT value FROM system.settings WHERE name='max_threads'").result_set)
```

**Expected result:** the pipeline prints read/filter/aggregate stages; the 8-thread run is faster than the 1-thread run on a large table.

## 7. Practice Exam Questions (with answers)

> ⚠️ Original, exam-style questions — not leaked exam content.

**Q1.** What is the main advantage of `PREWHERE` over `WHERE`?
**Answer:** `PREWHERE` reads only the columns referenced in the `PREWHERE` expression, filters rows, and then reads remaining columns for surviving rows — reducing I/O for selective filters. `WHERE` does not reorder column reads this way.

**Q2.** In a ClickHouse pipeline, what is the unit of data flowing between processors?
A. A single row.
B. A **block** (a column-vector batch, default up to `max_block_size` rows).
C. A whole part.
D. A compressed file.
**Answer: B.**

**Q3.** Which setting primarily controls how many CPUs a single query can use?
**Answer:** `max_threads`.

**Q4.** Default `max_block_size`?
**Answer:** 65 536 rows.

**Q5.** True/False: increasing `max_threads` always reduces query latency.
**Answer:** **False.** Gains stop at core/IO saturation; oversubscription adds overhead.

**Q6.** Which optimisation avoids an explicit sort when a query's `ORDER BY` matches the table sort key?
**Answer:** `optimize_read_in_order`.

**Q7.** Name the two-phase nature of aggregation on a multi-threaded query.
**Answer:** Parallel **partial** aggregate states (per thread) → **merging/finalising** aggregate states.

## 8. References

- [ClickHouse docs — query execution / pipeline](https://clickhouse.com/docs/en/guides/best-practices#query-optimization)
- [ClickHouse docs — PREWHERE](https://clickhouse.com/docs/en/sql-reference/statements/select/prewhere)
- [ClickHouse docs — EXPLAIN](https://clickhouse.com/docs/en/sql-reference/statements/explain)
- Related: [04-profiling-and-performance.md](04-profiling-and-performance.md), [05-tuning-settings.md](05-tuning-settings.md)

---

← Prev: [02 — Marks and Granules](02-marks-and-granules.md) · [Module 08 index](README.md) · Next: [04 — Profiling and Performance](04-profiling-and-performance.md) →
