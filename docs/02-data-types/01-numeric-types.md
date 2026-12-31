# Numeric Types — Integers, Floats, Decimals, Bool
> Module: 02-data-types | Difficulty: Beginner | Study priority: High

## 1. Concept

ClickHouse numeric types are **fixed-width** and **explicit**. There is no "auto-widening integer" like many
OLTP engines; you choose the exact width, and that width decides the on-disk size per row.

Three families:

- **Integers** — signed `Int8..Int256` and unsigned `UInt8..UInt256`, in 8-bit steps (`Int8`, `Int16`,
  `Int32`, `Int64`, `Int128`, `Int256`). `UInt512`/`Int512` exist but are rarely used.
- **Floating point** — `Float32` (4 bytes) and `Float64` (8 bytes), IEEE-754. Approximation, not exact.
- **Decimals** — exact fixed-point: `Decimal(P, S)` and the sized aliases `Decimal32/64/128/256(S)`.
- **`Bool`** — a thin alias over `UInt8` storing `0`/`1`.

On a columnar store, the *narrowest* type that fits is almost always the right choice: smaller columns fit
more rows per granule and compress better.

## 2. Syntax & Key APIs

```sql
-- Signed / unsigned integers
Int8  Int16  Int32  Int64  Int128  Int256
UInt8 UInt16 UInt32 UInt64 UInt128 UInt256

-- Floating point
Float32    -- 4 bytes, ~7 decimal digits
Float64    -- 8 bytes, ~16 decimal digits

-- Exact fixed point
Decimal(P, S)          -- 1 <= P <= 76, 0 <= S <= P
Decimal32(S)  = Decimal(9,  S)   --  4 bytes
Decimal64(S)  = Decimal(18, S)   --  8 bytes
Decimal128(S) = Decimal(38, S)   -- 16 bytes
Decimal256(S) = Decimal(76, S)   -- 32 bytes

-- Boolean (alias of UInt8, values 0/1)
Bool
```

| Type | Size | Range |
| --- | --- | --- |
| `Int8` / `UInt8` | 1 B | `-128:127` / `0:255` |
| `Int16` / `UInt16` | 2 B | `-32768:32767` / `0:65535` |
| `Int32` / `UInt32` | 4 B | `-2^31:2^31-1` / `0:2^32-1` |
| `Int64` / `UInt64` | 8 B | `-2^63:2^63-1` / `0:2^64-1` |
| `Int128` / `UInt128` | 16 B | up to ~3.4e38 |
| `Int256` / `UInt256` | 32 B | up to ~1.15e77 |

## 3. Worked Examples

```sql
-- Inspect sizes and ranges
SELECT toTypeName(1), toTypeName(toInt8(1)), toTypeName(1.0), toTypeName(toFloat32(1));
SELECT
  byteSize(toUInt8(1))  AS u8_bytes,   -- 1
  byteSize(toUInt32(1)) AS u32_bytes,  -- 4
  byteSize(toFloat64(1)) AS f64_bytes; -- 8

-- Bool is UInt8 underneath (storage), but reports its own type name
SELECT true, false, toBool(1), toBool(0);   -- 1,0,1,0
SELECT toTypeName(true), toTypeName(toUInt8(1));  -- Bool, UInt8

-- Decimals keep exact scale
SELECT toDecimal64(10.5, 2) + toDecimal64(2.25, 2);  -- 12.75
SELECT toTypeName(toDecimal64(1, 4));                -- Decimal(18, 4)

-- Pick a narrow type for the sample data
CREATE TABLE don_hang
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,     -- 0..255 is enough
    unit_price UInt32     -- VND fits UInt32
)
ENGINE = MergeTree
ORDER BY (city, order_time);
```

Overflow behaviour:

```sql
-- Integer overflow wraps around (same as C++), no exception
SELECT toUInt8(255) + toUInt8(1);   -- 0
SELECT toInt8(127) + toInt8(1);     -- -128

-- Decimal overflow throws
SELECT toDecimal32(999999999, 0) + toDecimal32(999999999, 0); -- DECIMAL_OVERFLOW

-- Detection instead of wrapping: use a wider type or accurateCast
SELECT accurateCast(300, 'UInt8');  -- throws CANNOT_CONVERT_TYPE / overflow
SELECT toUInt8(300);                -- wraps: 44
```

## 4. Tips & Tricks

- **Size to the data.** `UInt8` for `quantity`, `UInt32` for ids/prices, `UInt64` for hashes/snowflake ids.
- Prefer **unsigned** for values that can never be negative (ids, counts, prices).
- `Decimal(P, S)` is exact and the right choice for **money**; `Float64` is fine for statistics/metrics.
- `toTypeName()` and `byteSize()` are your debugging tools to confirm what the engine actually chose.
- Aggregates widen: `sum(UInt8)` returns `UInt64`, `sum(Float32)` returns `Float64` — a common exam craft.
- `sumWithOverflow(x)` keeps the input width and wraps on overflow — useful for modular checksums, not sums.

## 5. Common Pitfalls (Exam Traps)

- **Integers do NOT throw on overflow** — they wrap (two's complement). Only `Decimal` checks overflow
  (and even then `Decimal128/256` skip checks on `*` and `/`).
- **`Float32/64` are approximate.** `0.1 + 0.2 != 0.3` exactly; never compare floats for equality.
- **Aliases are traps.** `Bool` = `UInt8`; `BIT`/`SET` = `UInt64`; `YEAR` = `UInt16`. Do not assume a
  dedicated `BOOLEAN` storage type exists.
- **Type-prefix declarations are ignored.** `INT(8)`, `BIGINT(64)` parse but the number is discarded.
- **`Decimal` precision is fixed at insert**; inserting more fractional digits rounds to scale `S`.
- Dividing two floats by zero yields `inf`/`nan` (no error), unlike `intDiv` which throws on divisor `0`.

## 6. Hands-on Lab

Load `don_hang.csv` and verify the engine picked the types you intended.

```python
import clickhouse_connect, os
from dotenv import load_dotenv

load_dotenv()
client = clickhouse_connect.get_client(
    host=os.environ["HOST"], user=os.environ["USER_NAME"],
    password=os.environ["PASSWORD"], secure=True,
)

client.command("DROP TABLE IF EXISTS don_hang")
client.command("""
CREATE TABLE don_hang
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
) ENGINE = MergeTree ORDER BY (city, order_time)
""")

# Minutes ago: ingest the CSV
from io import BytesIO
client.command("INSERT INTO don_hang FORMAT CSVWithNames", csv_data)
```

```sql
-- Verify column types and sizes
SELECT name, type, position FROM system.columns
WHERE table = 'don_hang' ORDER BY position;

SELECT
  sum(quantity * unit_price)            AS revenue,       -- UInt64
  toTypeName(sum(quantity * unit_price)) AS revenue_type,
  avg(unit_price)                        AS avg_price,    -- Float64
  toTypeName(avg(unit_price))            AS avg_price_type
FROM don_hang;
```

**Expected:** `revenue` promotes to `UInt64`, `avg_price` is `Float64`. Confirm the `Float64` from `avg` and the
`UInt64` from `sum` — this is exactly what the exam asks.

## 7. Practice Exam Questions (with answers)

> *These are original, exam-style questions — not leaked or official exam content.*

**Q1 (MC).** What does `SELECT toUInt8(200) + toUInt8(100)` return?
- A. `300` as `UInt16`  B. an overflow exception  C. `44`  D. `NULL`

**A:** **C.** Integer overflow wraps modulo 256: `300 - 256 = 44`. No exception, no widening.

**Q2 (MC).** Which type stores money with *exact* decimal arithmetic?
- A. `Float64`  B. `Float32`  C. `Decimal(18, 4)`  D. `Int64`

**A:** **C.** `Decimal` is exact fixed-point. `Float64` is IEEE-754 and approximates.

**Q3 (Short).** Give the byte size and full range of `UInt16`.

**A:** 2 bytes; `[0 : 65535]`.

**Q4 (Short).** What type does `sum()` return for a `UInt8` input column, and why?

**A:** `UInt64`. Aggregation widens to avoid overflow during accumulation.

**Q5 (MC).** Which operation throws `DECIMAL_OVERFLOW`?
- A. `toUInt8(255) + 1`  B. `toFloat64(1)/0`  C. `toDecimal32(999999999,0)+toDecimal32(999999999,0)`  D. `toInt8(127)*2`

**A:** **C.** Decimal overflow is checked and throws; integer overflow wraps; float division by zero gives `inf`.

**Q6 (Short).** You store VND prices in `unit_price`. Which type and why? Write the column definition.

**A:** `UInt32` — prices are non-negative and fit `[0 : 4294967295]`; it is the narrowest convenient fit:
`unit_price UInt32`.

**Q7 (Short).** Write a query that lists every column of `don_hang` with its type from `system.columns`.

**A:**
```sql
SELECT name, type FROM system.columns
WHERE database = currentDatabase() AND table = 'don_hang'
ORDER BY position;
```

## 8. References

- [Int / UInt types](https://clickhouse.com/docs/en/sql-reference/data-types/int-uint)
- [Float types](https://clickhouse.com/docs/en/sql-reference/data-types/float)
- [Decimal types](https://clickhouse.com/docs/en/sql-reference/data-types/decimal)
- [Bool type](https://clickhouse.com/docs/en/sql-reference/data-types/boolean)
- [Arithmetic functions (overflow rules)](https://clickhouse.com/docs/en/sql-reference/functions/arithmetic-functions)
- Next: [String types →](./02-string-types.md) · [Special types (Nullable) →](./05-special-types.md)
