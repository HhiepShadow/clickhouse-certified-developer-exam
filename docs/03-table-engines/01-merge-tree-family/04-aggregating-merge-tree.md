# AggregatingMergeTree — Storing AggregateFunction States

> Module: 03-table-engines | Difficulty: Advanced | Exam weight: High

## 1. Concept

`AggregatingMergeTree` is the most powerful of the "specialised merge" engines. Instead of storing
*values*, its columns hold **`AggregateFunction` states** — the intermediate, mergeable
representations produced by `-State` aggregate functions.

Merge semantics: rows with the same **`ORDER BY` key** are combined by **merging their states**,
not by summing plain numbers. Because aggregate states are mergeable, you can:

- Ingest raw events, and
- Pre-aggregate them incrementally (per minute, per hour) so that querying a month is cheap, and
- Still combine partial states to get an exact result over any larger interval.

This is the **canonical ClickHouse aggregation pattern** and the reason `AggregatingMergeTree`
almost always appears together with a **materialized view**:

```
raw_events (MergeTree)  ──MV──>  agg_table (AggregatingMergeTree + AggregateFunction cols)
                                        │
              SELECT col, <fn>Merge(state) ... GROUP BY ...   ← read side
```

Key vocabulary:

- **`-State`** functions produce a state (write side / inside the MV `SELECT`):
  `sumState`, `countState`, `uniqState`, `avgState`, `quantilesState`, `minState`, ...
- **`-Merge`** functions combine states (read side): `sumMerge`, `countMerge`, `uniqMerge`, ...
- **`-If` / `-Array` combinators** compose: `sumStateIf`, `uniqMergeIf`, etc.

## 2. Syntax & Key APIs

```sql
CREATE TABLE agg
(
    city    LowCardinality(String),
    product LowCardinality(String),
    ts      DateTime,
    orders  AggregateFunction(count),
    revenue AggregateFunction(sum, UInt64),
    buyers  AggregateFunction(uniq, UInt32)
)
ENGINE = AggregatingMergeTree
ORDER BY (city, product, ts);      -- the grouping key

CREATE MATERIALIZED VIEW agg_mv TO agg AS
SELECT
    city, product,
    toStartOfHour(order_time) AS ts,
    countState()                          AS orders,
    sumState(toUInt64(quantity)*unit_price) AS revenue,
    uniqState(order_id)                   AS buyers
FROM raw_events
GROUP BY city, product, ts;

-- Read side: use the matching *Merge functions
SELECT
    city, product,
    sum(countMerge(orders))     AS orders,
    sum(revenue)                -- alias applied after sumMerge
FROM
(
    SELECT city, product,
           countMerge(orders)  AS orders,
           sumMerge(revenue)   AS revenue
    FROM agg
    GROUP BY city, product
)
GROUP BY city, product;
```

Important API rules:

- The `AggregateFunction` type **encodes both the aggregate and its argument types**:
  `AggregateFunction(sum, UInt64)`, `AggregateFunction(uniq, UInt32)`, `AggregateFunction(quantiles(0.5, 0.9), Float64)`.
- Write with `*State`, read with `*Merge` — **the function prefixes must match**.
- Inside the MV `SELECT`, grouping columns come first, then `*State(...)` expressions, all under a
  `GROUP BY` of the key columns.

## 3. Worked Examples

### 3.1 Hourly rollup of don_hang

```sql
CREATE TABLE raw_events
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = MergeTree ORDER BY (order_time, city);

CREATE TABLE hourly_stats
(
    city    LowCardinality(String),
    product LowCardinality(String),
    hour    DateTime,
    orders  AggregateFunction(count),
    revenue AggregateFunction(sum, UInt64),
    buyers  AggregateFunction(uniq, UInt32)
)
ENGINE = AggregatingMergeTree
ORDER BY (city, product, hour);

CREATE MATERIALIZED VIEW hourly_stats_mv TO hourly_stats AS
SELECT
    city,
    product,
    toStartOfHour(order_time)               AS hour,
    countState()                            AS orders,
    sumState(toUInt64(quantity)*unit_price) AS revenue,
    uniqState(order_id)                     AS buyers
FROM raw_events
GROUP BY city, product, hour;
```

Load (the MV fires per inserted block):

```sql
INSERT INTO raw_events
SELECT * FROM file('don_hang.csv', 'CSVWithNames',
 'order_id UInt32, order_time DateTime, city LowCardinality(String),
  product LowCardinality(String), quantity UInt8, unit_price UInt32');
```

Read the results:

```sql
SELECT
    city,
    product,
    sum(countMerge(orders))  AS orders,
    sumMerge(revenue)        AS revenue,
    uniqMerge(buyers)        AS buyers
FROM hourly_stats
GROUP BY city, product
ORDER BY revenue DESC;
```

### 3.2 Averaging with state (avgState/avgMerge)

```sql
-- store an average state per group
-- in MV:  avgState(toFloat64(quantity)) AS avg_qty
-- on read:
SELECT city, avgMerge(avg_qty) AS avg_quantity
FROM hourly_stats_avg
GROUP BY city;
```

### 3.3 Quantiles (median, p90)

```sql
-- MV column: quantilesState(0.5, 0.9)(toFloat64(quantity)) AS q
-- read side:
SELECT city, quantilesMerge(0.5, 0.9)(q) AS qs
FROM hourly_stats_q
GROUP BY city;
```

## 4. Tips & Tricks

- Always pair `AggregatingMergeTree` with an MV that does the `*State` work on `INSERT` — the raw
  table stays the source of truth; the agg table is a materialised summary.
- Name states after the aggregate (`sumState` → `sum` column) for readability.
- Because states are mergeable, an MV can be **re-created/backfilled** with `INSERT INTO ... SELECT
  ... *State(...) GROUP BY ...` from the raw table.
- Use `-If` combinators to aggregate conditionally:
  `countStateIf(quantity > 2)`, read back with `countMergeIf(...)`.
- For `avg`, store `AggregateFunction(avg, ...)` — never average averages by hand.
- Keep the number of distinct `*State` columns small; each carries overhead.

## 5. Common Pitfalls (Exam Traps)

- **Writing values instead of states.** Inserting `sum(x)` into an `AggregateFunction` column is
  invalid; you must use `sumState(x)`. Reading requires `sumMerge`.
- **Prefix mismatch** (`sumState` stored, `countMerge` read) → wrong type/result.
- **`AggregatingMergeTree` alone does nothing magical without the MV** producing states; a plain
  `INSERT ... SELECT sum(x)` will fail against the state column.
- **Reading states directly** (e.g. `SELECT revenue FROM agg`) returns an opaque binary value, not a
  number — always wrap with the `*Merge` function.
- **`GROUP BY` on read is still required** whenever states are spread across multiple rows/groups;
  merges reduce but don't eliminate the need to combine.
- **The MV only sees new inserts.** It does **not** backfill existing rows unless you run
  `INSERT INTO agg SELECT ... FROM raw` manually.
- Confusing it with `SummingMergeTree`: Aggregating supports *arbitrary* aggregates (uniq, avg,
  quantiles, max...) via states; Summing only sums numbers.

## 6. Hands-on Lab

Build an end-to-end aggregation pipeline on `don_hang.csv`.

1. Create `raw_events` (MergeTree) and `hourly_stats` (`AggregatingMergeTree`) + the MV from §3.1.
2. Bulk-load `don_hang.csv` into `raw_events`; verify the MV populated `hourly_stats`.
3. Query with `countMerge`/`sumMerge`/`uniqMerge` and compare against directly querying
   `raw_events`.
4. Demonstrate the backfill pattern: `INSERT INTO hourly_stats SELECT ... *State(...) ... FROM
   raw_events GROUP BY ...` and confirm totals stay identical.
5. Show the trap: `SELECT revenue FROM hourly_stats LIMIT 1` returns a binary state, not a number.

```python
import clickhouse_connect, os
from dotenv import load_dotenv
load_dotenv()
c = clickhouse_connect.get_client(host=os.getenv("HOST"),
    user=os.getenv("USER_NAME"), password=os.getenv("PASSWORD"), secure=True)

c.command("""CREATE TABLE IF NOT EXISTS raw_events
(order_id UInt32, order_time DateTime, city LowCardinality(String),
 product LowCardinality(String), quantity UInt8, unit_price UInt32)
ENGINE = MergeTree ORDER BY (order_time, city)""")
c.command("""CREATE TABLE IF NOT EXISTS hourly_stats
(city LowCardinality(String), product LowCardinality(String), hour DateTime,
 orders AggregateFunction(count), revenue AggregateFunction(sum, UInt64),
 buyers AggregateFunction(uniq, UInt32))
ENGINE = AggregatingMergeTree ORDER BY (city, product, hour)""")
c.command("""CREATE MATERIALIZED VIEW IF NOT EXISTS hourly_stats_mv TO hourly_stats AS
SELECT city, product, toStartOfHour(order_time) AS hour,
 countState() AS orders,
 sumState(toUInt64(quantity)*unit_price) AS revenue,
 uniqState(order_id) AS buyers
FROM raw_events GROUP BY city, product, hour""")

c.command("""INSERT INTO raw_events
SELECT * FROM file('don_hang.csv','CSVWithNames',
 'order_id UInt32, order_time DateTime, city LowCardinality(String),
  product LowCardinality(String), quantity UInt8, unit_price UInt32')""")

print(c.query("""SELECT city, sum(countMerge(orders)) orders, sumMerge(revenue) revenue
FROM hourly_stats GROUP BY city ORDER BY revenue DESC""").result_set)
```

## 7. Practice Exam Questions (with answers)

> **Original, exam-style questions** — not leaked or official content.

**Q1.** To insert into a column of type `AggregateFunction(sum, UInt64)`, which function do you use?
**A.** `sumState(...)` — writes produce states, not plain values.

**Q2.** How do you read a `AggregateFunction(uniq, UInt32)` column correctly?
**A.** `uniqMerge(col)` (optionally inside a `GROUP BY`).

**Q3.** Why is a materialized view almost always required with `AggregatingMergeTree`?
**A.** The MV performs the `*State` aggregation on insert; the engine itself only merges states — it
cannot create them from raw values.

**Q4.** `SELECT revenue FROM agg WHERE ...` returns strange binary text. Why?
**A.** The column stores an aggregate **state**; it must be decoded with `sumMerge(revenue)`.

**Q5.** You add an MV to `AggregatingMergeTree` for a table that already has 1 year of data. Are
past rows aggregated automatically?
**A.** No — MVs trigger on new inserts only. Backfill with
`INSERT INTO agg SELECT ... *State(...) GROUP BY ... FROM raw`.

**Q6.** Which pair is *mismatched*? `sumState`/`sumMerge`; `uniqState`/`uniqMerge`;
`avgState`/`sumMerge`.
**A.** `avgState`/`sumMerge` — the merge function must match the state function (`avgMerge`).

**Q7.** After merges, can you sum partial state rows across different granularities (e.g. hourly and
daily)?
**A.** Yes — states are mergeable, so combining partial states gives the exact result for the union
of intervals.

## 8. References

- ClickHouse docs — AggregatingMergeTree: <https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/aggregatingmergetree>
- ClickHouse docs — AggregateFunction type & combinators: <https://clickhouse.com/docs/en/sql-reference/data-types/aggregatefunction>
- Sibling: [05-collapsing-merge-tree](05-collapsing-merge-tree.md)
