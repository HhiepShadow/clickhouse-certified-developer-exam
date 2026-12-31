# Type Conversions & Nullable Semantics
> Module: 02-data-types | Difficulty: Intermediate | Study priority: High

## 1. Concept

ClickHouse converts types in three ways:

1. **Explicit cast** — `CAST(x AS T)`, the `x::T` shorthand, or a `to<Type>()` function
   (`toUInt32`, `toDate`, `toString`, `toDecimal64`, ...). These are the workhorses.
2. **Accurate cast** — `accurateCast(x, 'T')` (throws on overflow), `accurateCastOrNull` (returns `NULL`),
   and `to<Type>OrNull` / `to<Type>OrZero` variants. Use these when a bad value must not be silently mangled.
3. **Implicit coercion** — ClickHouse infers the common type when you mix types in an expression, a
   `UNION`, or a comparison. Result types follow a **"smallest type that fits all results"** rule.

`Nullable` interacts with all of the above: **any `NULL` operand makes the whole expression `Nullable`**.

## 2. Syntax & Key APIs

```sql
-- Standard cast
CAST(x AS UInt32)          CAST(x, 'UInt32')        x::UInt32

-- to<Type>() family
toUInt8/16/32/64/128/256   toInt8/16/32/64        toFloat32/64
toString  toFixedString(s, N)  toDate  toDate32  toDateTime  toDateTime64(x, p[, tz])
toDecimal32/64/128(x, S)   toUUID  toIPv4  toIPv6  toBool
-- ...OrNull / ...OrZero variants
toUInt32OrNull(x)  toUInt32OrZero(x)  toDateOrNull(x)  toDateTimeOrNull(x)

-- Accurate casts
accurateCast(x, 'T')        -- throws if it does not fit
accurateCastOrNull(x, 'T')  -- returns NULL if it does not fit
accurateCastOrDefault(x, 'T', default)

-- Introspection
toTypeName(x)               -- e.g. 'Nullable(UInt16)'
toColumnTypeName(x)         -- storage type without domain wrapper

-- Nullable helpers
toNullable(x)  assumeNotNull(x)  ifNull(x, alt)  coalesce(a, b)  nullIf(a, b)
isNull(x)  isNotNull(x)

-- Bit-level reinterpret (no value change)
reinterpretAsUInt32(x)  reinterpretAsString(x)  reinterpretAsDate(x)
```

## 3. Worked Examples

```sql
-- Explicit casts
SELECT toUInt32('123') AS n, toTypeName(n);             -- 123, UInt32
SELECT toDate('2026-12-29'), toDateTime('2026-12-29 10:00:00');
SELECT toDecimal64(12.3456, 2) AS d;                    -- 12.35 (rounded to scale 2)
SELECT CAST('550e8400-e29b-41d4-a716-446655440000' AS UUID);
SELECT 42::String AS s;                                 -- '42'

-- Integer literal inference (smallest fitting type)
SELECT toTypeName(1)     AS t1,   -- UInt8
       toTypeName(256)   AS t2,   -- UInt16
       toTypeName(70000) AS t3,   -- UInt32
       toTypeName(-1)    AS t4;   -- Int8
SELECT toTypeName(3.14);                      -- Float64 (literals with '.' are Float64)

-- Promotion: "smallest type that fits all results"
SELECT toTypeName(toUInt8(1)  + toUInt8(1))  AS u8_plus_u8,   -- UInt16
       toTypeName(toUInt32(1) * toUInt32(1)) AS u32_mul_u32,  -- UInt64
       toTypeName(toUInt32(1) * toInt32(1))  AS u32_mul_i32,  -- Int64 (signed wins)
       toTypeName(toFloat32(1) * 2.0)        AS f32_x_lit;    -- Float64

-- Nullable propagation
SELECT toTypeName(toNullable(1) + 1) AS n;   -- Nullable(UInt16)
SELECT toTypeName(NULL + 1)          AS m;   -- Nullable(UInt8)
SELECT toTypeName(nullIf(42, 42))    AS k;   -- Nullable(UInt8)
SELECT toTypeName(ifNull(NULL, 0));          -- UInt8 (Nullable removed)

-- Safe casts vs wrapping casts
SELECT toUInt8(300)                          AS wraps;      -- 44  (silent wrap)
SELECT accurateCastOrNull(300, 'UInt8')      AS or_null;    -- NULL
-- SELECT accurateCast(300, 'UInt8');        -- throws (TOO_LARGE_VALUE)
SELECT toUInt32OrZero('not a number')        AS or_zero;    -- 0

-- Casting the sample-data columns safely at ingest
SELECT
  toUInt32(order_id)                AS order_id,
  toDateTime(order_time)            AS order_time,
  accurateCast(quantity, 'UInt8')   AS quantity,
  toUInt32(unit_price)              AS unit_price
FROM don_hang
LIMIT 5;
```

## 4. Tips & Tricks

- **`toTypeName()` is your best debugging tool** — run it on any expression to see the exact result type.
- Use **`accurateCast*` / `to<Type>OrNull`** when loading external data: catch overflow/parse failures as
  `NULL` (or an exception) instead of silently wrapping.
- **Prefer `to<Type>()` for readability**, `::` for brevity, and `CAST(... AS T)` for dynamic type strings.
- **Match literals to column types** to keep the primary index usable: `WHERE user_id = 12345`, not
  `WHERE toString(user_id) = '12345'` (wrapping the column disables index pruning).
- **`reinterpretAs*` reinterprets bits**, it does *not* convert values (`reinterpretAsUInt32` of a
  `Float32` gives a garbage-looking integer — that is the IEEE bit pattern).
- To **drop `Nullable` safely**, use `ifNull(x, default)`; use `assumeNotNull(x)` only when you are certain.

## 5. Common Pitfalls (Exam Traps)

- **`to<Type>()` and `CAST` do not protect against overflow** — `toUInt8(300)` returns `44` (wrap).
  `accurateCast` throws; `accurateCastOrNull` returns `NULL`.
- **`NULL` type is `Nullable(Nothing)`.** Operations propagate `Nullable`: `NULL + 1` is `Nullable(UInt8)`.
- **`x = NULL` is `NULL`, not `false`.** Use `isNull(x)` / `IS NULL`.
- **`CAST(NULL AS String)` fails** (`Cannot convert NULL to non-nullable`); cast to `Nullable(String)`.
- **Composite types cannot be `Nullable`** (`Nullable(Array(...))` is rejected).
- **Never use `Nullable` in `ORDER BY` / `PRIMARY KEY` / `PARTITION BY`.** The null-mask bloats the sparse
  index, slows sorting/merges, and blocks some optimizations. Model "missing" with a `DEFAULT` value
  (`0`, `''`, `toDate(0)`) instead.
- **Integer→`Date` quirk:** casting a `UInt32/Int32/UInt64/Int64` value ≥ `65536` to `Date` is treated as a
  **Unix timestamp**, not a day count.
- **`LowCardinality(Nullable(String))`** is legal but heavy — usually a design smell.

## 6. Hands-on Lab

```sql
-- 1. Prove the promotion rule yourself
SELECT toTypeName(0) AS t0,
       toTypeName(0 + 0) AS t_add1,        -- UInt16
       toTypeName(0 + 0 + 0) AS t_add2,    -- UInt32
       toTypeName(0 + 0 + 0 + 0) AS t_add3;-- UInt64

-- 2. Show a silent wrap vs an accurate cast
SELECT toUInt8(300) AS wrapped, accurateCastOrNull(300, 'UInt8') AS safe;  -- 44, NULL

-- 3. DEFAULT instead of Nullable for a clean key
CREATE TABLE orders_keyed
(
    city  LowCardinality(String) DEFAULT '',
    note  String                 DEFAULT '',
    id    UInt32,
    ts    DateTime
) ENGINE = MergeTree ORDER BY (city, ts);   -- no Nullable in the key

-- 4. Safe bulk cast of an external CSV using accurate casts
INSERT INTO orders_keyed (city, note, id, ts)
SELECT
    assumeNotNull(city),
    ifNull(note, ''),
    toUInt32(id),
    toDateTime(ts)
FROM raw_orders;   -- fails loudly if id/ts cannot be converted
```

Python:

```python
# Detect rows that would fail an accurate cast before inserting
q = client.query("""
  SELECT count() FROM don_hang
  WHERE accurateCastOrNull(quantity, 'UInt8') IS NULL
""")
print("rows with non-castable quantity:", q.result_set[0][0])
```

## 7. Practice Exam Questions (with answers)

> *Original, exam-style questions — not leaked or official exam content.*

**Q1 (MC).** `SELECT toTypeName(toUInt8(1) + toUInt8(1))` returns?
- A. `UInt8`  B. `UInt16`  C. `UInt32`  D. `Int16`

**A:** **B. `UInt16`.** The result type is the smallest type that can represent all possible sums of two
`UInt8` values (max 510).

**Q2 (MC).** Which call returns `NULL` for `300` instead of wrapping or throwing?
- A. `toUInt8(300)`  B. `CAST(300 AS UInt8)`  C. `accurateCast(300, 'UInt8')`  D. `accurateCastOrNull(300, 'UInt8')`

**A:** **D.** `toUInt8`/`CAST` wrap (→ 44); `accurateCast` throws; `accurateCastOrNull` returns `NULL`.

**Q3 (Short).** What type is `NULL + 1`, and why?

**A:** `Nullable(UInt8)`. `NULL` has type `Nullable(Nothing)`, and `Nullable` propagates through arithmetic.

**Q4 (Short).** Why is `WHERE toString(user_id) = '12345'` bad, and what should it be?

**A:** Applying a function to the column prevents the primary/sparse index from being used (no pruning).
Write `WHERE user_id = 12345` so the column stays a bare, indexable key.

**Q5 (MC).** Which statement about `Nullable` in keys is correct?
- A. It is recommended for optional keys  B. It has no cost  C. It bloats the key and should be avoided
  D. It speeds up sorting

**A:** **C.** `Nullable` adds a null-mask column; avoid it in `ORDER BY`/`PRIMARY KEY`/`PARTITION BY`.

**Q6 (Short).** Rewrite `note Nullable(String)` to a non-nullable column that treats "no note" as empty.

**A:** `note String DEFAULT ''` (then filter with `note != ''` instead of `IS NULL`).

**Q7 (Short).** You must load a CSV where `quantity` may be out of `UInt8` range. Write a safe ingestion
expression that turns bad values into `0` and still loads the row.

**A:** `toUInt8OrZero(quantity)` (or `accurateCastOrDefault(quantity, 'UInt8', 0)`).

## 8. References

- [Type conversion functions](https://clickhouse.com/docs/en/sql-reference/functions/type-conversion-functions)
- [Arithmetic functions (result-type rules)](https://clickhouse.com/docs/en/sql-reference/functions/arithmetic-functions)
- [Nullable](https://clickhouse.com/docs/en/sql-reference/data-types/nullable)
- [CAST operator](https://clickhouse.com/docs/en/sql-reference/functions/type-conversion-functions#cast)
- Related: [Special types](./05-special-types.md) · [Numeric types](./01-numeric-types.md) · [String types](./02-string-types.md)
