# Practice Bank 05 — Storage Internals & Optimization

> 10 **original, exam-style** questions (not real exam content). Topics: parts/merges,
> partition/order keys, skip indexes, codecs, projections.
> Cover the answer, attempt it, then compare.

---

### Q1. What are ClickHouse "parts" and "partitions"?

A. They are the same thing
B. A *partition* is a logical group of data (from `PARTITION BY`); a *part* is a physical file
   created by an insert, later merged into larger parts
C. A *part* is a column; a *partition* is a row
D. Parts exist only on replicas

**Answer:** **B.** `PARTITION BY` splits the table into disjoint **partitions** (e.g. per month).
Within each partition, every `INSERT` produces one or more immutable **parts**; background merges
combine parts into larger ones. Keeping partitions coarse avoids the "too many parts" problem.

---

### Q2. What is a *granule* and how does the primary index use it?

A. A single row; the index points to each row
B. A block of `index_granularity` rows (default 8192); the sparse index stores one mark per granule
C. A compressed column file
D. A replica unit

**Answer:** **B.** Data is read in **granules** of `index_granularity` rows (default 8192). The
primary index stores the key value of the first row of each granule (a **mark**), so it can skip
whole granules whose key range cannot match the query's filter. This is why it is called a
**sparse** index — far smaller than a per-row index.

---

### Q3. What is the difference between `PARTITION BY` and `ORDER BY` in a MergeTree table?

A. They are interchangeable
B. `PARTITION BY` splits data into coarse physical units; `ORDER BY` defines the sort order within
   each partition and drives the primary index
C. `ORDER BY` splits data; `PARTITION BY` sorts it
D. Only `ORDER BY` affects storage

**Answer:** **B.** `PARTITION BY` groups rows into partitions (choose a coarse key like
`toYYYYMM(date)`); `ORDER BY` (the sorting key) determines the on-disk order within a partition and
the primary index used for pruning. A common mistake is to over-partition (e.g. by exact timestamp),
creating thousands of tiny parts.

---

### Q4. Which skip index type is best for a column with **low-cardinality, enumerable** values
you filter with equality?

A. `minmax`
B. `set`
C. `ngrambf_v1`
D. `tokenbf_v1`

**Answer:** **B. `set`.** A `set` skip index stores the distinct values per granule, so the engine
can skip granules that cannot contain a queried value. `minmax` is best for range/ordered data;
`bloom_filter`/`tokenbf_v1` for membership over strings; `ngrambf_v1` for substring matching.
Note these are optional data-skipping indexes — only the primary key is mandatory.

---

### Q5. (Short answer) Write the DDL to add a `minmax` skip index on the `ts` column.

**Answer:**

```sql
ALTER TABLE events
  ADD INDEX idx_ts ts TYPE minmax GRANULARITY 4;
```

`GRANULARITY 4` means each index mark covers 4 granules (granularity × `index_granularity` rows).
After adding, existing data is indexed on the next merge, or force it with
`ALTER TABLE events MATERIALIZE INDEX idx_ts;`. `minmax` stores the min/max of `ts` per index
block and lets range filters skip granules that fall outside the bounds.

---

### Q6. (Short answer) When would you apply a `Delta`/`DoubleDelta` codec vs `ZSTD`?

**Answer:** Use **`Delta`** (or `DoubleDelta`) on monotonically increasing / slowly changing
integer or timestamp columns — it stores differences and compresses them far better than a
general codec. Use **`DoubleDelta`** for regular-interval sequences (e.g. evenly spaced
timestamps). Use **`ZSTD(level)`** as a strong general-purpose codec for arbitrary data (and for
strings). `Gorilla` suits slowly-changing floats; `LZ4` (default) is the fastest/lightest. Combine
them, e.g. `CODEC(Delta, ZSTD(3))`.

---

### Q7. What is a projection in ClickHouse?

A. A view that stores no data
B. An alternative physical sort/aggregation of a table's data that the optimizer can use transparently
C. A materialized view refreshed on a schedule
D. A column alias

**Answer:** **B.** A projection is an extra, pre-sorted (and optionally pre-aggregated) copy of the
data stored **within the same table**. The query optimizer silently uses a projection when the
query's grouping/ordering matches it, avoiding a scan + sort. Example:

```sql
ALTER TABLE hits ADD PROJECTION p (SELECT city, count() GROUP BY city);
```

It differs from a materialized view, which is a separate table populated by a trigger.

---

### Q8. Which statement about background merges is correct?

A. Merges require manual `OPTIMIZE` to run
B. Merges run automatically, combining parts and applying engine logic (dedup/sum/collapse)
C. Merges block all inserts
D. Merges never reduce part count

**Answer:** **B.** ClickHouse runs background merges continuously; they combine parts and apply
engine semantics (Replace/Sum/Collapse). `OPTIMIZE TABLE ... FINAL` forces a merge on demand but
is expensive. Merges reduce part count and are essential to performance and to engine guarantees
(which is why those guarantees only hold *after* merges).

---

### Q9. (Short answer) A query filtering on `user_id` (high cardinality) is slow. The table's
`ORDER BY` is `(event_date, user_id)`. What is the problem and how would you improve it?

**Answer:** With `ORDER BY (event_date, user_id)`, the primary index is only useful for pruning on
the **leading** column `event_date`; a filter on `user_id` alone cannot prune granules (the sort
order is dominated by date). Options: (1) add a **skip index** on `user_id` (e.g. `bloom_filter`
or `set`) to skip granules; (2) reconsider the sorting key if `user_id` is the dominant filter;
(3) keep the query's date filter to leverage the leading key. There is a trade-off — you cannot
optimize for every filter with a single sort order, which is exactly what projections/skip indexes
address.

---

### Q10. (Short answer) Why can a `LowCardinality` + `ZSTD` combination sometimes be slower or
larger than plain `String` + `LZ4`?

**Answer:** `LowCardinality` dictionary-encodes values; if the column is actually
**high-cardinality**, the per-part dictionary becomes large and adds indirection on every read,
with little compression benefit — sometimes worse than a plain `String`. Similarly `ZSTD` trades
CPU for size: on already-fast-to-compress data it can add latency without a meaningful gain.
The rule is to match the encoding/codec to the data's cardinality and access pattern rather than
applying them universally.

---

## Answer key summary

| Q | Answer |
| --- | --- |
| 1 | B — partition = logical group, part = physical file |
| 2 | B — granule of 8192 rows; sparse index stores marks |
| 3 | B — `PARTITION BY` coarse, `ORDER BY` = sort/primary index |
| 4 | B — `set` skip index for enumerable equality |
| 5 | `ADD INDEX ... TYPE minmax GRANULARITY 4` |
| 6 | `Delta`/`DoubleDelta` for monotonic; `ZSTD` general |
| 7 | B — intra-table alternative sort/aggregation |
| 8 | B — automatic background merges |
| 9 | Leading key dominates; add skip index / reconsider key |
| 10 | Match encoding/codec to cardinality |

---

[← Ingestion](04-ingestion.md) · [Next: Operations →](06-operations.md)
