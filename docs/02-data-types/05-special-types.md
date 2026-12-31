# Special Types — Nullable, Nothing, Interval, AggregateFunction, Network, Geo, Domain
> Module: 02-data-types | Difficulty: Advanced | Study priority: High

## 1. Concept

Beyond the everyday types, ClickHouse has "special" types that change **semantics**, **storage layout**, or
**how values are parsed/printed**:

- **`Nullable(T)`** — value type plus a *null mask* (an extra `UInt8` column), so any value can be `NULL`.
- **`Nothing`** — the type of the `NULL` literal only; you cannot store a `Nothing` column.
- **`Interval`** — arithmetic offsets for date/time (`INTERVAL 1 DAY`).
- **`AggregateFunction` / `SimpleAggregateFunction`** — store pre-computed aggregation state for
  `AggregatingMergeTree` and materialized views.
- **`IPv4` / `IPv6`** — network addresses with human-readable I/O.
- **Geo types** — `Point`, `Ring`, `Polygon`, `MultiPolygon` (plus line strings).
- **`Domain`** — a "tag" on a base type that changes type name + parsing/printing but **adds no constraints**.

## 2. Syntax & Key APIs

```sql
Nullable(T)                          -- T can be a scalar type
Nothing                              -- only ever the type of a bare NULL
Interval                             -- via literals: INTERVAL n <unit>

AggregateFunction(func, T1, ...)         -- stores the intermediate state
SimpleAggregateFunction(func, T)         -- stores the final value, merges with func

IPv4  IPv6                               -- 4 B (UInt32) / 16 B (FixedString(16))
Point  Ring  Polygon  MultiPolygon       -- Tuple(Float64,Float64) family
Domain                              -- base type + display/parse behaviour
```

```sql
-- Nullable helpers
isNull(x)  isNotNull(x)  ifNull(x, alt)  coalesce(a, b, ...)  nullIf(a, b)
toNullable(x)  assumeNotNull(x)  CAST(x AS Nullable(String))

-- Network
toIPv4('192.168.1.1')  toIPv6('::1')  IPv4NumToString(n)  IPv4StringToNum(s)
IPv4CIDRToRange(ip, 24)  isIPv4String(s)  isIPv6String(s)

-- Geo
pointInPolygon((x, y), polygon)  readWKT / writeWKT   -- GIS functions

-- Aggregation combinators
sumState(x) -> sumMerge(state)      uniqState(x) -> uniqMerge(state)
```

## 3. Worked Examples

```sql
-- Nullable: an extra null-mask byte accompanies the value column
SELECT isNull(NULL), isNotNull(1), ifNull(NULL, 0) AS v;   -- 1,1,0
SELECT toTypeName(NULL) AS null_literal_type;              -- Nullable(Nothing)
SELECT toTypeName(toNullable('x'));                        -- Nullable(String)

-- A Nullable column physically = value column + UInt8 mask
CREATE TABLE lc_null (
    id   UInt32,
    note Nullable(String)
) ENGINE = MergeTree ORDER BY id;
SELECT name, type FROM system.columns WHERE table = 'lc_null';  -- note, Nullable(String)

-- Interval arithmetic
SELECT now() + INTERVAL 1 DAY AS tomorrow, toDate('2026-01-01') + INTERVAL 2 WEEK AS two_weeks;
SELECT toTypeName(INTERVAL 1 DAY);                         -- IntervalDay

-- Network types
SELECT toIPv4('192.168.1.1') AS ip4, toTypeName(ip4),        -- IPv4
       IPv4NumToString(toIPv4('192.168.1.1')) AS back;       -- '192.168.1.1'
SELECT toIPv6('::1') AS ip6, toTypeName(ip6);                -- IPv6

-- Geo: Point = Tuple(Float64, Float64)
SELECT (1.5, 2.5)::Point AS p, pointInPolygon((0,0), [(0,0),(2,0),(2,2),(0,2)]) AS inside; -- 1

-- AggregateFunction via state combinators
CREATE TABLE visits (
    city   LowCardinality(String),
    ustate AggregateFunction(uniq, UInt64)
) ENGINE = AggregatingMergeTree ORDER BY city;
INSERT INTO visits SELECT city, uniqState(order_id) FROM don_hang GROUP BY city;
SELECT city, uniqMerge(ustate) AS uniq_orders FROM visits GROUP BY city;

-- SimpleAggregateFunction keeps the value directly, no -Merge needed
CREATE TABLE sales (
    city  LowCardinality(String),
    total SimpleAggregateFunction(sum, UInt64)
) ENGINE = AggregatingMergeTree ORDER BY city;
INSERT INTO sales SELECT city, sum(quantity * unit_price) FROM don_hang GROUP BY city;
SELECT city, sum(total) FROM sales GROUP BY city;

-- Domain: IPv4 is a domain over UInt32; no value constraints are added
ALTER TABLE hits MODIFY COLUMN ip IPv4;    -- but NOT if ip is part of the index
```

## 4. Tips & Tricks

- **Avoid `Nullable` when a sensible default exists.** `quantity UInt8 DEFAULT 0` beats
  `quantity Nullable(UInt8)` — it is half the storage and query-friendly.
- **Never use `Nullable` for `ORDER BY`, `PRIMARY KEY`, or `PARTITION BY`** — it adds a mask column to the
  key and prevents efficient index pruning. Use `DEFAULT` instead.
- `LowCardinality` **and `Nullable` are different features**: `LowCardinality(Nullable(String))` pairs a
  dictionary with a mask and is usually a red flag.
- Prefer **`SimpleAggregateFunction`** when the merge function is trivial (`sum`, `min`, `max`, `any`) — it
  avoids the serialize/deserialize of `AggregateFunction` state.
- Use **`IPv4`/`IPv6` domains** instead of raw `UInt32`/`String` for addresses — same storage, readable I/O.
- `assumeNotNull(x)` drops the `Nullable` wrapper *without* checking — only use it when you know the value
  is never `NULL`.

## 5. Common Pitfalls (Exam Traps)

- **Composite types cannot be `Nullable`.** `Nullable(Array(String))`, `Nullable(Map(...))`,
  `Nullable(Tuple(...))`, and `Nullable(Point)` are **rejected** with *"Nested type … cannot be inside
  Nullable type"*. Use an empty collection + a separate flag, or `Array(Nullable(T))` when only *elements*
  are nullable.
- **`Nullable` costs storage and speed.** It is a value column *plus* a `UInt8` mask, and it inhibits some
  optimizations.
- **`Nothing` is not a storable type.** It only appears as the payload of `Nullable(Nothing)` for the
  `NULL` literal.
- **`NULL` comparisons are not `= NULL`.** Use `IS NULL` / `isNull(x)`; `x = NULL` yields `NULL`.
- **`Interval` is not an integer.** `INTERVAL 1 DAY` is an `IntervalDay`; you cannot `GROUP BY` it directly
  (wrap in e.g. `toDate` first).
- **`AggregateFunction` values are opaque states** — you must read them with the matching `-Merge`.
  `SELECT ustate` shows binary state, not a number.
- **`Domain` adds no constraints.** Even `IPv4` accepts any `UInt32` bit pattern; it only *formats* and
  *parses*. It does not restrict values.

## 6. Hands-on Lab

```sql
-- 1. Demonstrate the Nullable mask cost
CREATE TABLE null_cost (a Nullable(UInt32), b UInt32 DEFAULT 0) ENGINE = MergeTree ORDER BY b;
INSERT INTO null_cost SELECT if(number % 5 = 0, NULL, toUInt32(number)) AS a, toUInt32(number)
FROM numbers(100000);
SELECT
  sum(byteSize(a)) AS nullable_bytes,   -- 4 + 1 mask per row
  sum(byteSize(b)) AS default_bytes     -- 4 per row
FROM null_cost;

-- 2. AggregatingMergeTree with an AggregateFunction state
CREATE TABLE city_uniq (
  city LowCardinality(String),
  u AggregateFunction(uniqExact, UInt32)
) ENGINE = AggregatingMergeTree ORDER BY city;

INSERT INTO city_uniq
SELECT city, uniqExactState(order_id) FROM don_hang GROUP BY city;

SELECT city, uniqExactMerge(u) AS uniq_orders FROM city_uniq GROUP BY city ORDER BY uniq_orders DESC;

-- 3. Geo containment
SELECT pointInPolygon((0.5, 0.5), [(0,0),(1,0),(1,1),(0,1)]) AS inside; -- 1
```

## 7. Practice Exam Questions (with answers)

> *Original, exam-style questions — not leaked or official exam content.*

**Q1 (MC).** Which declaration is **rejected** by ClickHouse?
- A. `Nullable(String)`  B. `Nullable(UInt32)`  C. `Nullable(Array(String))`  D. `Nullable(Date)`

**A:** **C.** Composite types (Array/Map/Tuple/Geo/AggregateFunction) cannot be wrapped in `Nullable`.

**Q2 (MC).** What is the storage cost of `Nullable(UInt32)` per row?
- A. 4 bytes  B. 5 bytes  C. 8 bytes  D. variable

**A:** **B.** 4 bytes for the value + 1 byte null-mask = 5 bytes.

**Q3 (Short).** What is the type of the bare `NULL` literal, and why can't you create a `Nothing` column?

**A:** `Nullable(Nothing)`. `Nothing` is a placeholder type that can hold no values, so it can never be a
materialised column type — it exists only to describe the `NULL` literal.

**Q4 (MC).** `IPv4` is a **Domain** over which base type, and how many bytes does it use?
- A. `String`, variable  B. `UInt32`, 4 bytes  C. `UInt64`, 8 bytes  D. `FixedString(16)`, 16 bytes

**A:** **B.** `IPv4` is a domain over `UInt32` (4 bytes). (`IPv6` = 16 bytes, over `FixedString(16)`.)

**Q5 (Short).** You need a per-city exact-distinct order count that stays mergeable. Which column type and
which functions do you use?

**A:** Column type `AggregateFunction(uniqExact, UInt32)`; write with `uniqExactState(...)`, read with
`uniqExactMerge(...)` — usable with `AggregatingMergeTree`/materialized views.

**Q6 (Short).** Why should you avoid `Nullable` in an `ORDER BY` key, and what is the better alternative?

**A:** It stores an extra null-mask in the key, enlarges the sparse index, slows sorts/merges, and blocks
some pruning optimizations. Prefer a non-nullable column with a `DEFAULT` value (e.g. `0` or `''`).

**Q7 (Short).** Write a query returning the polygon test for point `(0.5, 0.5)` inside the unit square.

**A:** `SELECT pointInPolygon((0.5, 0.5), [(0,0),(1,0),(1,1),(0,1)]) AS inside;` → `1`.

## 8. References

- [Nullable](https://clickhouse.com/docs/en/sql-reference/data-types/nullable)
- [Nothing](https://clickhouse.com/docs/en/sql-reference/data-types/nothing)
- [Interval](https://clickhouse.com/docs/en/sql-reference/data-types/special-data-types/interval)
- [AggregateFunction](https://clickhouse.com/docs/en/sql-reference/data-types/aggregatefunction)
- [SimpleAggregateFunction](https://clickhouse.com/docs/en/sql-reference/data-types/simpleaggregatefunction)
- [IPv4](https://clickhouse.com/docs/en/sql-reference/data-types/domains/ipv4) · [IPv6](https://clickhouse.com/docs/en/sql-reference/data-types/domains/ipv6)
- [Geo types](https://clickhouse.com/docs/en/sql-reference/data-types/geo)
- [Domains](https://clickhouse.com/docs/en/sql-reference/data-types/domains)
- Related: [Composite types](./04-composite-types.md) · [Type conversions & Nullable →](./06-type-conversions-and-nullable.md)
