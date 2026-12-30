# Array / Map / Tuple Functions

> Module: 05-querying | Difficulty: Intermediate–Advanced | Exam weight: Medium–High

## 1. Concept

ClickHouse has first-class **composite types**: `Array(T)`, `Map(K, V)`, `Tuple(...)`, `Nested(...)`. They let a
single row carry a collection, which is powerful for analytics (event lists, tags, per-row key/value attributes).

Three ideas dominate this topic:

- **`arrayJoin`** — turns one row containing an array into **many rows**, one per element (a row *multiplier*).
- **`ARRAY JOIN`** — the clause form of the same idea, joined against one or more array columns.
- **Map & tuple access** — `map['key']`, `mapKeys`/`mapValues` for maps; `t.1`/`tupleElement(t, i)` for tuples.

Arrays also have a large "higher-level" function library (`arrayMap`, `arrayFilter`, `arrayReduce`, `arraySort`,
`arrayDistinct`, `arrayCumSum`, ...). Lambdas used by these are covered in
[Higher-Order Functions](06-higher-order-functions.md).

## 2. Syntax & Key APIs

Array basics:

```sql
SELECT
    [1, 2, 3]                          AS a,
    length(a)                          AS n,
    arrayElement(a, 1)                 AS first,      -- 1-based
    has(a, 2)                          AS contains,
    indexOf(a, 3)                      AS pos,        -- 0 if absent
    arrayConcat(a, [4, 5])             AS longer,
    arraySlice(a, 2, 2)                AS middle,
    arraySort([3, 1, 2])               AS sorted,
    arrayDistinct([1, 1, 2])           AS distinct,
    arraySum(a)                        AS total,
    arrayCumSum(a)                     AS cumulative;
```

`arrayJoin` (produces multiple rows) and `ARRAY JOIN` (clause):

```sql
SELECT arrayJoin([1, 2, 3]) AS x;                       -- 3 rows

SELECT city, product
FROM don_hang
ARRAY JOIN ['a', 'b'] AS tag;                           -- each row -> 2 rows

SELECT city, order_id
FROM don_hang
ARRAY JOIN groupArray(order_id) AS order_id;            -- explode a collected array
```

`groupArray` collectors and `arrayMap`/`arrayFilter`/`arrayReduce`:

```sql
SELECT city, groupArray(product) AS products FROM don_hang GROUP BY city;

SELECT arrayMap(x -> x * 2, [1, 2, 3])     AS doubled;
SELECT arrayFilter(x -> x > 1, [1, 2, 3])  AS filtered;
SELECT arrayReduce('sum', [1, 2, 3])       AS total;    -- 6
```

Map and Tuple:

```sql
SELECT
    map('a', 1, 'b', 2)                     AS m,
    m['a']                                  AS a_val,       -- 1
    mapKeys(m)                              AS ks,
    mapValues(m)                            AS vs,
    mapContains(m, 'b')                     AS has_b;

SELECT tuple(1, 'x') AS t, t.1 AS n, tupleElement(t, 2) AS s;
SELECT toTypeName(CAST(map('k', 1), 'Map(String, UInt8)'));
```

## 3. Worked Examples

### 3.1 Explode an array into rows

```sql
SELECT arrayJoin([10, 20, 30]) AS v;
```

### 3.2 ARRAY JOIN over a stored array column

```sql
CREATE TABLE orders_tags (order_id UInt32, tags Array(String))
ENGINE = MergeTree ORDER BY order_id;

INSERT INTO orders_tags VALUES (1, ['drink','hot']), (2, ['food']);

SELECT order_id, tag
FROM orders_tags
ARRAY JOIN tags AS tag
ORDER BY order_id;
```

### 3.3 Per-city product list, then explode

```sql
SELECT city, arrayJoin(groupArray(product)) AS product
FROM don_hang
GROUP BY city;
```

### 3.4 Map access and aggregation

```sql
SELECT city, map(city, count()) AS cnt
FROM don_hang GROUP BY city;
```

### 3.5 Tuple element access

```sql
SELECT
    (1, 'Ha Noi')     AS t1,          -- a Tuple literal
    t1.2              AS city_name,   -- second element
    untuple(t1)       AS cols;        -- split into separate columns
```

## 4. Tips & Tricks

- `arrayJoin` is a **row multiplier** — use it to flatten arrays, but beware it changes row counts.
- `ARRAY JOIN` is usually clearer and faster than `arrayJoin` in the `SELECT` list for stored arrays.
- `LEFT ARRAY JOIN` keeps rows with empty arrays (emits default values) instead of dropping them.
- Arrays are 1-based: `arrayElement(a, 1)` is the first element; `a[1]` is shorthand.
- `groupArray` + `arrayJoin` round-trips an array through a `GROUP BY`.
- `arrayReduce('agg', arr)` applies an aggregate such as `sum`, `avg`, `max`, `uniq` to an array.
- Maps are good for **sparse** attributes; use `mapContains` before indexing to avoid defaults.
- `untuple` flattens a tuple into individual columns in `SELECT`.

## 5. Common Pitfalls (Exam Traps)

- **Trap:** thinking `arrayJoin` filters rows — it **multiplies** them; it never removes rows by itself.
- **Trap:** array indices are **1-based**, not 0-based.
- **Trap:** `m['missing']` returns the value type's **default** (e.g. `0`), not an error or NULL.
- **Trap:** `arrayFilter`/`arrayMap` need a **lambda** argument, not a column name.
- **Trap:** `ARRAY JOIN` on an empty array **drops** the row unless you use `LEFT ARRAY JOIN`.
- **Trap:** `arrayElement` with an out-of-range index returns the default, not an error.
- **Trap:** mixing `Array` and `Tuple` semantics — `t.1` indexes a tuple, `a[1]` indexes an array.

## 6. Hands-on Lab

```sql
-- 0. Base data
CREATE TABLE don_hang
(
    order_id UInt32, order_time DateTime, city LowCardinality(String),
    product LowCardinality(String), quantity UInt8, unit_price UInt32
) ENGINE = MergeTree ORDER BY (city, product, order_time);

INSERT INTO don_hang
SELECT order_id, order_time, city, product, quantity, unit_price
FROM file('don_hang.csv', 'CSVWithNames',
          'order_id UInt32, order_time DateTime, city String, product String, quantity UInt8, unit_price UInt32');

-- 1. Collect then explode products per city
SELECT city, arrayJoin(groupArray(product)) AS product
FROM don_hang GROUP BY city ORDER BY city LIMIT 20;

-- 2. Deduplicate products per city
SELECT city, arrayDistinct(groupArray(product)) AS products
FROM don_hang GROUP BY city ORDER BY city;

-- 3. Map of product -> units, then read a key
SELECT product, map('units', sum(quantity)) AS m, m['units'] AS units
FROM don_hang GROUP BY product ORDER BY units DESC;

-- 4. Tuple arithmetic
SELECT (1, 2) AS t, t.1 + t.2 AS s;
```

## 7. Practice Exam Questions (with answers)

> Exam-style questions written for study — not leaked or official exam content.

**Q1. What does `arrayJoin([1,2,3])` do in the `SELECT` list?**
A. Sums to 6.  B. **Produces 3 rows.**  C. Filters to 2.  D. Errors.
**Answer: B.**

**Q2. Arrays in ClickHouse are indexed starting at …**
A. 0.  B. **1.**  C. -1.  D. type-dependent.
**Answer: B.**

**Q3. `m['missing']` on a `Map(String, UInt8)` returns …**
A. `NULL`.  B. an error.  C. **`0` (the value type's default).**  D. the last value.
**Answer: C.**

**Q4. Which applies an aggregate to an array?**
A. `arrayMap('sum', a)`.  B. **`arrayReduce('sum', a)`.**  C. `arraySum('sum', a)`.  D. `sum(a)`.
**Answer: B.**

**Q5. `ARRAY JOIN` on an empty array …**
A. errors.  B. **drops the row** (unless `LEFT ARRAY JOIN`).  C. returns NULL.  D. duplicates the row.
**Answer: B.**

**Q6. Which returns the keys of a map?**
A. `mapValues(m)`.  B. **`mapKeys(m)`.**  C. `keys(m)`.  D. `m.keys`.
**Answer: B.**

**Q7. How do you access the second element of a tuple `t`?**
A. `t[2]`.  B. **`t.2` or `tupleElement(t, 2)`.**  C. `t(2)`.  D. `t->2`.
**Answer: B.**

**Q8. `arrayFilter(x -> x > 1, [1,2,3])` returns …**
A. `[1,2,3]`.  B. **`[2,3]`.**  C. `2`.  D. `[1]`.
**Answer: B.**

## 8. References

- [Array functions](https://clickhouse.com/docs/en/sql-reference/functions/array-functions)
- [ARRAY JOIN](https://clickhouse.com/docs/en/sql-reference/statements/select/array-join)
- [Map](https://clickhouse.com/docs/en/sql-reference/data-types/map) · [Tuple](https://clickhouse.com/docs/en/sql-reference/data-types/tuple)
- See also: [Higher-Order Functions](06-higher-order-functions.md)
