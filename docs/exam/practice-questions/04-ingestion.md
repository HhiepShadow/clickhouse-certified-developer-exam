# Practice Bank 04 — Data Ingestion

> 10 **original, exam-style** questions (not real exam content). Topics: `INSERT`, input
> formats, bulk load, batching, Kafka, client libraries.
> Cover the answer, attempt it, then compare.

---

### Q1. Which is the most efficient way to load a large local CSV into a table?

A. One `INSERT ... VALUES` per row via a script loop
B. `clickhouse-client --query "INSERT INTO t FORMAT CSV" < data.csv`
C. `INSERT INTO t SELECT * FROM data.csv`
D. Running `OPTIMIZE` first, then inserting

**Answer:** **B.** `clickhouse-client` streaming a file into `INSERT ... FORMAT CSV` sends data
in blocks and lets the server batch it into few parts. Inserting one row at a time creates one
**part per insert** (the "too many parts" problem) and is extremely slow. There is no
`SELECT * FROM file.csv` syntax without the `file()` table function.

---

### Q2. Which input format expects **one JSON object per line**?

A. `JSON`
B. `JSONEachRow`
C. `JSONCompactEachRow`
D. `Values`

**Answer:** **B. `JSONEachRow`.** It parses newline-delimited JSON objects (NDJSON), the
streaming-friendly format. `JSON` expects a single JSON document (with metadata), which is
harder to stream. `JSONCompactEachRow` uses arrays-per-line instead of objects.

---

### Q3. Why can inserting one tiny row at a time degrade a MergeTree table?

A. It corrupts the primary key
B. Each insert creates a part, and thousands of tiny parts slow merges and queries ("too many parts")
C. It disables compression
D. Nothing happens; ClickHouse batches automatically by default

**Answer:** **B.** Every `INSERT` becomes at least one new data **part**. Many small parts
overwhelm background merging and query planning (ClickHouse warns/blocks beyond
`parts_to_throw_insert`). Fixes: batch inserts, use larger `insert` blocks, or enable
`async_insert` to let the server buffer and merge small inserts.

---

### Q4. What does `async_insert = 1` do?

A. Makes `INSERT ... SELECT` asynchronous
B. Lets the server buffer and batch small inserts before committing them as parts
C. Disables deduplication
D. Streams inserts over Kafka only

**Answer:** **B.** With `async_insert`, the server accumulates incoming rows from many small
inserts and flushes them as fewer, larger blocks — ideal for high-frequency single-row writers.
Note it can change insert semantics: by default `wait_for_async_insert = 1` waits for the flush,
while `0` returns immediately (at-least-once risk).

---

### Q5. (Short answer) Describe how to ingest continuously from Kafka into a MergeTree table.

**Answer:** Create a table with `ENGINE = Kafka` configured with `kafka_broker_list`,
`kafka_topic_list`, `kafka_group_name`, and the input `format` (e.g. `JSONEachRow`). Create a
target `MergeTree` table, then a `MATERIALIZED VIEW` that selects from the Kafka table and
inserts into the target (optionally parsing/transforming via `JSONExtract*`). The Kafka engine is
a consumer queue — it does not persist data; the MV does the storing. Tune `kafka_num_consumers`
for parallelism.

---

### Q6. Which format is fastest for ClickHouse-to-ClickHouse transfer?

A. CSV
B. JSONEachRow
C. Native
D. Values

**Answer:** **C. `Native`.** The `Native` format is ClickHouse's internal binary columnar
format — no parsing/escaping, minimal overhead — making it the fastest for server-to-server
copies. Use it with `remote()`/`cluster()` or when dumping between instances.

---

### Q7. (Short answer) You are loading Parquet files stored on S3. How would you query/ingest
them without first downloading to local disk?

**Answer:** Use the `s3()` table function (or the `S3` table engine):

```sql
INSERT INTO events
SELECT * FROM s3('https://<bucket>.s3.amazonaws.com/path/*.parquet', 'Parquet');
```

The two-argument form auto-detects the schema; add an access key / secret key (and a `structure`)
only when the bucket requires credentials or auto-detection is impossible. ClickHouse reads
object storage directly and can glob a path. Prefer this over downloading, and batch into the
destination MergeTree to avoid many small parts.

---

### Q8. Which Python client is the modern, HTTP-based option for ClickHouse?

A. `psycopg2`
B. `clickhouse_connect`
C. `mysqlclient`
D. `sqlite3`

**Answer:** **B. `clickhouse_connect`.** It speaks ClickHouse's native/HTTP protocols (with
bindings to the fast Rust codecs), supports inserts and queries, and is the modern successor to
`clickhouse-driver`. The others are drivers for different databases.

---

### Q9. (Short answer) What is `clickhouse-local`, and when is it useful for ingestion work?

**Answer:** `clickhouse-local` is a standalone binary that runs the full ClickHouse query engine
**without a server**, operating directly on local files. It is ideal for ad-hoc exploration,
format conversion (e.g. CSV → Parquet), and pre-processing before an `INSERT`. Example:
`clickhouse-local --query "SELECT count() FROM file('data.csv', 'CSV')"`.

---

### Q10. (Short answer) Give two ways to tune how many rows a single insert batches into a part,
and explain the trade-off.

**Answer:** (1) Server-side batching on insert is controlled by `min_insert_block_size_rows`
(default 1,048,576) and `min_insert_block_size_bytes` — the server accumulates to this block
size before forming a part. (2) The client can send larger blocks (bigger `INSERT ... FORMAT`
payloads) or use `max_insert_block_size`. Trade-off: **larger blocks** → fewer, bigger parts
(better merges/query performance) but higher memory use and longer latency per insert; **smaller
blocks** → lower latency but more/smaller parts. `optimize_on_insert = 1` can also merge blocks
on the fly at a CPU cost.

---

## Answer key summary

| Q | Answer |
| --- | --- |
| 1 | B — stream file via `INSERT ... FORMAT CSV` |
| 2 | B — `JSONEachRow` (NDJSON) |
| 3 | B — one part per insert → "too many parts" |
| 4 | B — server-side batching of small inserts |
| 5 | Kafka engine → MV → MergeTree |
| 6 | C — `Native` |
| 7 | `s3()` table function (read objects directly) |
| 8 | B — `clickhouse_connect` |
| 9 | Server-less engine for local files / conversion |
| 10 | `min_insert_block_size_*` / bigger client blocks |

---

[← Querying](03-querying.md) · [Next: Optimization →](05-optimization.md)
