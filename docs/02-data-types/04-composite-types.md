# Composite Types — Array, Tuple, Map, Nested, JSON
> Module: 02-data-types | Difficulty: Advanced | Study priority: High

## 1. Concept

ClickHouse is **columnar**, so composite types are not opaque blobs — they are **broken into sub-columns**.
Understanding the physical layout is what separates a pass from a fail:

- `Array(T)` → a flattened `T` column + an **offsets** sub-column delimiting each row.
- `Tuple(T1, T2, …)` → one sub-column per element; named tuples keep the field names.
- `Map(K, V)` → internally an array of pairs, exposed as `.keys Array(K)` and `.values Array(V)`.
- `Nested(a T, b U)` → a fixed set of parallel arrays (`n.a`, `n.b`) — an "array of structs".
- `JSON` → the native type (GA in 25.3) storing each JSON path as a typed sub-column; replaces the
  deprecated `Object('json')`.

## 2. Syntax & Key APIs

```sql
Array(T)                       -- e.g. Array(String), Array(UInt8), Array(Array(Int32))
Tuple(T1, T2, ...)             -- positional
Tuple(name1 T1, name2 T2, ...) -- named tuple
Map(K, V)                      -- e.g. Map(String, UInt32)
Nested(a T1, b T2)             -- flattened arrays, e.g. Nested(product String, qty UInt8)

-- Native JSON with optional hints
JSON                                            -- dynamic paths
JSON(max_dynamic_paths=N, max_dynamic_types=M,
     some.path TypeName,
     SKIP path.to.skip,
     SKIP REGEXP 'regexp')

Object('json')                                  -- DEPRECATED, prefer JSON
```

Key functions:

```sql
-- Arrays
range(5)                     -- [0,1,2,3,4]
length(arr)                  -- element count
has(arr, x)                  -- membership       indexOf(arr, x)  -- 1-based or 0
arr[1]                       -- arrayElement, 1-based!
arrayJoin(arr)               -- expands to rows
arrayMap(x -> x*2, arr)      arrayFilter(x -> x > 0, arr)
arrayDistinct(arr)           arraySort(arr)      arrayConcat(a, b)
groupArray(x)                groupUniqArray(x)   -- aggregation -> Array

-- Tuples & Maps
tuple(1, 'a')                tupleElement(t, 1)  t.1
map('k1', 1, 'k2', 2)        m['k1']             mapKeys(m)  mapValues(m)

-- JSON
JSONAllPaths(doc)  JSONExtract(doc, 'Type', 'path')  doc.path  visitParamExtractString(...)
```

## 3. Worked Examples

```sql
-- Array constants and functions
SELECT [1,2,3] AS a, length(a) AS n, has(a, 2) AS has2, a[1] AS first;  -- [1,2,3],3,1,1
SELECT range(5);                                      -- [0,1,2,3,4]
SELECT arrayMap(x -> x * x, range(4));                -- [0,1,4,9]
SELECT arrayFilter(x -> x > 1, [1,2,3]);              -- [2,3]

-- arrayJoin: one row per element
SELECT arrayJoin(['Ha Noi','Da Nang']) AS c;

-- Named tuple: field access
SELECT tuple(1, 'x') AS t, t.1 AS a, t.2 AS b;
SELECT CAST(tuple(1,'x'), 'Tuple(n UInt8, s String)').s AS s;

-- Map: build, read, aggregate
SELECT map('a', 1, 'b', 2) AS m, m['a'] AS a_val, mapKeys(m), mapValues(m);

-- Aggregate an array per group
SELECT city, groupUniqArray(product) AS products, count() AS orders
FROM don_hang GROUP BY city;

-- Nested (per-order line items)
CREATE TABLE order_lines
(
    order_id UInt32,
    items Nested(product String, qty UInt8, price UInt32)
) ENGINE = MergeTree ORDER BY order_id;

INSERT INTO order_lines VALUES (1, ['Banh mi','Ca phe'], [2,1], [20000,25000]);
SELECT order_id, items.product, items.qty, items.price FROM order_lines;

-- Native JSON
CREATE TABLE events_json (id UInt32, payload JSON) ENGINE = MergeTree ORDER BY id;
INSERT INTO events_json FORMAT JSONEachRow
  {"id":1,"payload":{"city":"TP HCM","qty":3,"meta":{"src":"app"}}}
;
SELECT payload.city AS city, payload.meta.src AS src FROM events_json;
SELECT payload.qty * 2 AS doubled FROM events_json;
```

Physical layout (verify it yourself):

```sql
-- Sub-columns reveal the structure
SELECT name, type FROM system.columns
WHERE table = 'order_lines' ORDER BY name;
-- items.product Array(String), items.qty Array(UInt8), items.price Array(UInt32)
```

## 4. Tips & Tricks

- **Arrays are 1-indexed.** `arr[0]` returns the *default value* (not an error) — watch for this.
- Prefer `arrayJoin` + `GROUP BY` over Python loops for "explode" patterns; it stays columnar.
- `Nested` columns are queried with **dot notation** (`items.product`), which returns an `Array`.
- For JSON with **known hot paths**, declare **type hints** in the `JSON(...)` declaration so those paths
  become first-class typed sub-columns (no per-query extraction cost).
- `Map` is great for sparse label sets; for fixed, known keys prefer a `Tuple` or flat columns.
- `groupArray`/`groupUniqArray` are the aggregation echo of `Array` — useful for building per-group lists.

## 5. Common Pitfalls (Exam Traps)

- **`arr[0]` and out-of-range indices return the type default** (`''`, `0`, `[]`), silently. There is no
  bounds exception by default.
- **`Nested` is not an array of tuples at the SQL level** — you cannot `ORDER BY nested_col` directly; you
  address its sub-columns (`n.a`), each an independent `Array`.
- **`Object('json')` is deprecated** — the exam expects the native `JSON` type (GA 25.3). Don't answer with
  `Object('json')`.
- **`Map` keys are not unique-indexed**: `m['missing']` returns the value type's default, never `NULL`
  (unless values are `Nullable`).
- **Tuples are ordered** — `tuple(1,'a')` is not the same type as `tuple('a',1)`. Element access is
  positional or by name, not by JSON-like path.
- **Array of Array has 2 offsets levels** (`col.size0`, `col.size1`); a naive `length()` only gives the outer
  length.

## 6. Hands-on Lab

```sql
-- 1. Build an array per city
SELECT city, groupUniqArray(product) AS menu FROM don_hang GROUP BY city;

-- 2. Explode product arrays and count (one row per city×product)
SELECT city, arrayJoin(groupUniqArray(product)) AS product, count() AS n
FROM don_hang GROUP BY city ORDER BY city, n DESC;

-- 3. Map of per-city revenue
SELECT mapFromArrays(cities, revs) AS revenue_map
FROM (
    SELECT groupArray(city) AS cities, groupArray(revenue) AS revs
    FROM (SELECT city, sum(quantity*unit_price) AS revenue FROM don_hang GROUP BY city)
);

-- 4. JSON payload ingestion and path queries
SELECT payload.city, count() FROM events_json GROUP BY payload.city;
SELECT payload.qty, sum(payload.qty) FROM events_json GROUP BY payload.qty;
```

Python:

```python
client.insert('order_lines',
              [[2, ['Tra sua','Ca phe'], [1, 2], [30000, 25000]]],
              column_names=['order_id', 'items.product', 'items.qty', 'items.price'])
print(client.query("SELECT items.product FROM order_lines").result_set)
```

## 7. Practice Exam Questions (with answers)

> *Original, exam-style questions — not leaked or official exam content.*

**Q1 (MC).** What does `SELECT [10,20,30][0]` return?
- A. `10`  B. an error  C. `0`  D. `NULL`

**A:** **C.** Arrays are 1-indexed; index `0` returns the element type's default (`0`), not an error.

**Q2 (Short).** How is an `Array(String)` column physically stored in a MergeTree table?

**A:** As a flattened `String` sub-column containing all elements concatenated, plus a `UInt64` offsets
sub-column (`<col>.size0`) delimiting the start of each row's slice.

**Q3 (MC).** Which type is the modern replacement for `Object('json')`?
- A. `Map(String, String)`  B. `Nested`  C. `JSON`  D. `String`

**A:** **C.** The native `JSON` type (GA in ClickHouse 25.3); `Object('json')` is deprecated.

**Q4 (Short).** Write a query that returns, per `city`, the set of distinct products as an array.

**A:**
```sql
SELECT city, groupUniqArray(product) AS products FROM don_hang GROUP BY city;
```

**Q5 (MC).** Given `CREATE TABLE t (id UInt32, items Nested(product String, qty UInt8))`, how do you read
the products?
- A. `SELECT items FROM t`  B. `SELECT items.product FROM t`  C. `SELECT items->product FROM t`
  D. `SELECT items['product'] FROM t`

**A:** **B.** `Nested` is accessed via dot notation on its sub-columns, returning an `Array(String)`.

**Q6 (Short).** What does `arrayJoin(city_array)` do to the result set?

**A:** It expands each array value into one output row per element (a "lateral explode"), duplicating the
other columns of the row.

**Q7 (Short).** Write a `Map` literal with two entries and read the first value.

**A:** `SELECT map('a', 1, 'b', 2)['a'];` → `1`.

## 8. References

- [Array](https://clickhouse.com/docs/en/sql-reference/data-types/array)
- [Tuple](https://clickhouse.com/docs/en/sql-reference/data-types/tuple)
- [Map](https://clickhouse.com/docs/en/sql-reference/data-types/map)
- [Nested](https://clickhouse.com/docs/en/sql-reference/data-types/nested-data-structures/nested)
- [JSON data type](https://clickhouse.com/docs/en/sql-reference/data-types/newjson)
- [Array functions](https://clickhouse.com/docs/en/sql-reference/functions/array-functions)
- Related: [Special types →](./05-special-types.md) · [Module 05 — Querying](../05-querying/README.md)
