# Higher-Order Functions

> Module: 05-querying | Difficulty: Advanced | Exam weight: Medium–High

## 1. Concept

A **higher-order function** takes a **lambda** as an argument and applies it over a collection. Lambdas are
written `param -> expression`, and with multiple parameters `(a, b) -> expression`. They let you express
map/filter/fold logic directly in SQL over arrays.

Core higher-order functions:

| Function | Meaning |
| --- | --- |
| `arrayMap(f, arr...)` | Apply `f` element-wise, return a new array |
| `arrayFilter(f, arr)` | Keep elements where `f` is truthy |
| `arrayReduce('agg', arr)` | Apply a named aggregate (`sum`, `max`, `uniq`, ...) |
| `arrayFold(f, arr, init)` | Left fold: `f(acc, x)` from `init` |
| `arrayExists(f, arr)` | 1 if any element satisfies `f` |
| `arrayAll(f, arr)` | 1 if all elements satisfy `f` |
| `arrayCount(f, arr)` | Count elements satisfying `f` |
| `arrayFirst(f, arr)` | First element satisfying `f` (default otherwise) |
| `arraySort(f, arr)` | Sort by key `f` (or plain `arraySort(arr)`) |

Lambdas are **pure**: they use only their declared parameters and literals/constants from the expression.

## 2. Syntax & Key APIs

```sql
-- Single-parameter lambda
SELECT arrayMap(x -> x * x, [1, 2, 3]);              -- [1,4,9]

-- Multi-parameter lambda (element-wise over parallel arrays)
SELECT arrayMap((x, y) -> x + y, [1, 2], [10, 20]);  -- [11,22]

-- Filter / exists / all / count
SELECT arrayFilter(x -> x % 2 = 0, [1, 2, 3, 4]);    -- [2,4]
SELECT arrayExists(x -> x > 3, [1, 2, 3]);           -- 0
SELECT arrayAll(x -> x > 0, [1, 2, 3]);              -- 1
SELECT arrayCount(x -> x > 2, [1, 2, 3, 4]);         -- 2

-- Fold (left fold with an accumulator and an initial value)
SELECT arrayFold((acc, x) -> acc + x, [1, 2, 3, 4], toUInt64(0));   -- 10

-- Sorting with a key lambda
SELECT arraySort(x -> -x, [1, 3, 2]);                -- [3,2,1]

-- Reduce applies a named aggregate function over the whole array
SELECT arrayReduce('uniq', [1, 1, 2, 3]);            -- 3
```

Nested/composed lambdas are allowed:

```sql
SELECT arrayMap(x -> x + 1, arrayFilter(x -> x > 1, [1, 2, 3]));   -- [3,4]
```

## 3. Worked Examples

### 3.1 Square every element

```sql
SELECT arrayMap(x -> x * x, [1, 2, 3, 4]) AS squares;   -- [1,4,9,16]
```

### 3.2 Aggregate columns per row

```sql
SELECT product,
       groupArray(quantity)                    AS quantities,
       arraySum(groupArray(quantity))          AS total_qty,
       arrayReduce('max', groupArray(quantity)) AS max_qty
FROM don_hang GROUP BY product;
```

### 3.3 Filter and transform

```sql
SELECT arrayMap(x -> upper(x),
                arrayFilter(x -> length(x) > 5, ['banh mi', 'tra', 'ca phe']));
```

### 3.4 Fold to a running sum

```sql
SELECT arrayFold((acc, x) -> acc + x, [10, 20, 30], toUInt64(0)) AS total;   -- 60
```

### 3.5 Apply a lambda over map values

```sql
WITH map('a', 1, 'b', 2) AS m
SELECT mapFromArrays(mapKeys(m), arrayMap(x -> x * 10, mapValues(m)));  -- {'a':10,'b':20}
```

## 4. Tips & Tricks

- Prefer `arrayFold` for accumulations, `arrayMap` for transforms, `arrayFilter` for selection.
- `arrayMap` with several arrays zips them element-wise (shorter array length wins).
- `arrayReduce('aggName', arr)` avoids writing a manual fold for aggregates that already exist.
- Combine higher-order functions with `groupArray` to process a group's values as an array.
- Use `arraySort(x -> key(x), arr)` to sort by a computed key.
- Lambdas are compiled inline, so deeply nested calls still run efficiently.

## 5. Common Pitfalls (Exam Traps)

- **Trap:** lambdas have **no capture** — they cannot reference outer columns; pass values as arguments.
- **Trap:** confusing `arrayReduce` (named aggregate string) with `arrayFold` (lambda fold).
- **Trap:** `arrayFilter`/`arrayMap` require a **lambda**, not a function name string.
- **Trap:** `arrayMap` over different-length arrays stops at the **shorter** length.
- **Trap:** `arrayExists`/`arrayAll` return `UInt8` (`0`/`1`), not booleans.
- **Trap:** `arrayFold`'s initial value type drives the accumulator type — pass a typed literal (e.g. `toUInt64(0)`).
- **Trap:** a lambda parameter name shadows nothing global; it is a fresh binding.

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

-- 1. Per-city array of quantities and their sum/max
SELECT city,
       groupArray(quantity)                     AS qty_arr,
       arraySum(groupArray(quantity))           AS total_qty,
       arrayReduce('max', groupArray(quantity)) AS max_qty
FROM don_hang GROUP BY city ORDER BY city;

-- 2. Keep only big orders per city, then count them
SELECT city,
       arrayFilter(x -> x >= 3, groupArray(quantity)) AS big_orders
FROM don_hang GROUP BY city ORDER BY city;

-- 3. Fold unit prices into a total
SELECT arrayFold((acc, x) -> acc + x, groupArray(unit_price), toUInt64(0)) AS price_sum
FROM don_hang;

-- 4. Sort products by total units, descending
SELECT city, arraySort(x -> -x, groupArray(quantity)) AS sorted_qty
FROM don_hang GROUP BY city ORDER BY city;
```

## 7. Practice Exam Questions (with answers)

> Exam-style questions written for study — not leaked or official exam content.

**Q1. Which function applies a lambda element-wise?**
A. `arrayReduce`.  B. **`arrayMap`.**  C. `arraySum`.  D. `groupArray`.
**Answer: B.**

**Q2. What does `arrayFold((acc, x) -> acc * x, [1,2,3,4], toUInt64(1))` return?**
A. `10`.  B. **`24`.**  C. `4`.  D. `[1,2,6,24]`.
**Answer: B.**

**Q3. `arrayMap((x, y) -> x + y, [1,2], [10,20])` returns …**
A. `[11,22]`.  B. `[1,10,2,20]`.  C. `[21,42]`.  D. `[1,2,10,20]`.
**Answer: A.**

**Q4. Which counts elements satisfying `x > 5`?**
A. `arraySum`.  B. **`arrayCount(x -> x > 5, arr)`.**  C. `arrayReduce`.  D. `length`.
**Answer: B.**

**Q5. `arrayReduce('max', [1,7,3])` returns …**
A. `[1,7,3]`.  B. **`7`.**  C. `3`.  D. `11`.
**Answer: B.**

**Q6. Can a ClickHouse lambda capture a column from the enclosing query?**
A. Yes, always.  B. **No — it only uses its parameters plus literals/constants (pass values in).**  C. Only in `WITH`.
D. Only with `arrayMap`.
**Answer: B.**

**Q7. `arrayExists(x -> x > 10, [1,2,3])` returns …**
A. `1`.  B. **`0`.**  C. `[1,2,3]`.  D. `NULL`.
**Answer: B.**

**Q8. Which sorts an array by a computed descending key?**
A. `arraySort(arr)`.  B. **`arraySort(x -> -x, arr)`.**  C. `arrayReverse(arr)`.  D. `arrayDistinct(arr)`.
**Answer: B.**

## 8. References

- [Higher-order functions](https://clickhouse.com/docs/en/sql-reference/functions/higher-order-functions)
- [Array functions](https://clickhouse.com/docs/en/sql-reference/functions/array-functions)
- See also: [Array / Map / Tuple Functions](05-array-map-tuple-functions.md) · [Aggregations](02-aggregations.md)
