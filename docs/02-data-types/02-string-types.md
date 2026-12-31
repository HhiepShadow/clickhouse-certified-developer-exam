# String, FixedString, Enum, UUID & LowCardinality
> Module: 02-data-types | Difficulty: Intermediate | Study priority: High

## 1. Concept

ClickHouse has **no separate character type**. Text is stored in `String` as an **arbitrary byte array** —
ClickHouse does *not* validate UTF-8, it just stores bytes. Consequently `length()` counts **bytes** and
`lengthUTF8()` counts **code points**; getting this wrong is a classic exam trap.

Around the core `String` type sit several specialised types:

- **`FixedString(N)`** — exactly `N` bytes per value, zero-padded on the right.
- **`Enum8` / `Enum16`** — a closed set of named string constants stored as integers.
- **`UUID`** — a 16-byte identifier stored as `UInt128`.
- **`LowCardinality(T)`** — a *modifier*, not a storage type: dictionary-encodes repeated values.

## 2. Syntax & Key APIs

```sql
String                 -- arbitrary-length byte array (aliases: VARCHAR, TEXT, BLOB, CLOB, BINARY)
FixedString(N)         -- exactly N bytes, right-padded with 0x00

Enum8('name1' = 1, 'name2' = 2, ...)      -- Int8-backed,  up to 256 values
Enum16('name1' = 1, 'name2' = 2, ...)     -- Int16-backed, up to 65536 values

UUID                   -- 16 bytes, stored as UInt128, byte-swapped halves

LowCardinality(String) -- dictionary encoding over an underlying type
```

Helper functions:

```sql
length(s)          -- bytes           lengthUTF8(s)   -- characters
empty(s)           -- length == 0     notEmpty(s)
lower(s) / upper(s) / lowerUTF8(s) / upperUTF8(s)
substring(s, off, len)                -- byte-based
concat(a, b, ...)                     -- || operator
position(haystack, needle)            -- 1-based byte offset
splitByChar(',', s)                   -- -> Array(String)
toFixedString(s, N)                   -- pads to N bytes
toString(x)                           -- cast any type to String
generateUUIDv4()                      -- random UUID v4
toUUID('550e8400-e29b-41d4-a716-446655440000')
UUIDStringToNum(s) / UUIDNumToString(x)
```

## 3. Worked Examples

```sql
-- String stores bytes; length vs lengthUTF8 differ for multibyte text
SELECT length('Ca phe'), lengthUTF8('Ca phe');        -- 6, 6
SELECT length('Cà phê'), lengthUTF8('Cà phê');        -- 8, 6

-- Strict UTF-8 functions skip invalid bytes
SELECT validUTF8('abc'), validUTF8('a\xff');

-- FixedString pads with zero bytes (padded length always == N)
SELECT toFixedString('ab', 4) AS fs, length(fs) AS padded_len;  -- 'ab\0\0', 4
-- SELECT toFixedString('abcde', 4);      -- throws: Too large value for FixedString(4)

-- Enum: stored as its integer code
CREATE TABLE orders_enum (city Enum8('Ha Noi' = 1, 'Da Nang' = 2, 'TP HCM' = 3))
ENGINE = MergeTree ORDER BY city;
INSERT INTO orders_enum VALUES ('Ha Noi'), ('TP HCM');
SELECT city, CAST(city, 'Int8') FROM orders_enum;   -- 'Ha Noi',1  'TP HCM',3

-- UUID round-trips through string and number
SELECT toUUID('550e8400-e29b-41d4-a716-446655440000') AS u, toTypeName(u);
SELECT UUIDStringToNum('550e8400-e29b-41d4-a716-446655440000');

-- LowCardinality collapses repeated values
CREATE TABLE don_hang
(
    order_id UInt32, order_time DateTime,
    city     LowCardinality(String),
    product  LowCardinality(String),
    quantity UInt8, unit_price UInt32
) ENGINE = MergeTree ORDER BY (city, order_time);

SELECT city, count() FROM don_hang GROUP BY city;      -- fast: dictionary is prebuilt
SELECT uniqExact(city) FROM don_hang;                  -- check cardinality before choosing LC
```

## 4. Tips & Tricks

- Use **`LowCardinality(String)` when distinct values are small** (rule of thumb **< ~100,000**, and ideally
  far fewer): it shrinks storage 5–100× and speeds up `GROUP BY` and equality/`IN` filters.
- Use plain **`String` for high-cardinality data** (emails, URLs, `user_agent`, free text). A big dictionary
  adds indirection and can be **larger** than the raw strings.
- `FixedString(N)` is ideal for fixed-length keys: currency codes, MD5/SHA (16/32 B), IP binaries, tags.
- Prefer `Enum8/16` over plain strings for **status/label columns** with a known, small domain — you get
  declaration-time validation and compact storage.
- Store IDs as integers (`UInt64`) not strings; string primary keys inflate the sparse index and sort slower.
- Convert later: `ALTER TABLE t MODIFY COLUMN c LowCardinality(String)` — but it rewrites the whole column.

## 5. Common Pitfalls (Exam Traps)

- **`String` is bytes, not characters.** `length('Cà phê')` = 8 (bytes), not 6. Use `lengthUTF8` for text.
- **`LowCardinality` is not free.** Above ~100k distinct values it *hurts*; `uniqExact()` first.
- **`LowCardinality` changes sort semantics.** In `ORDER BY`, a `LowCardinality` column sorts by its
  **dictionary index**, not the raw string bytes — so key ordering may not be lexicographic.
- **`LowCardinality` and plain `String` in a `JOIN`** require implicit casts; wrap with `toString()`.
- **`FixedString(N)` pads, never trims on read.** Compare with the padded literal or `trimRight`.
- **`UUID` supports comparison operators only**, not arithmetic; it is stored as `UInt128`.
- **`Enum8` values must be unique and fit `Int8`**; duplicate names/codes are rejected at DDL time.

## 6. Hands-on Lab

```sql
-- 1. Insert and inspect LowCardinality cardinality before committing
SELECT uniqExact(city)    AS city_card,     -- 3  -> great for LC
       uniqExact(product) AS product_card,  -- ~4 -> great for LC
       uniqExact(order_id) AS order_card    -- high -> keep as UInt32
FROM don_hang;

-- 2. Compare storage with and without LowCardinality
SELECT
  sum(byteSize(city))                          AS lc_bytes,
  sum(length(city)) + count()                  AS raw_bytes
FROM don_hang;

-- 3. Enum instead of String for the city dimension
ALTER TABLE don_hang MODIFY COLUMN city Enum8('Ha Noi'=1,'Da Nang'=2,'TP HCM'=3);

-- 4. UUID keys: store as UUID, join via toString only when needed
SELECT generateUUIDv4() AS new_id, toTypeName(new_id);
```

Python check with `clickhouse_connect`:

```python
client.command("ALTER TABLE don_hang MODIFY COLUMN city LowCardinality(String)")
print(client.query("SELECT toTypeName(city) FROM don_hang LIMIT 1").result_set)
# (('LowCardinality(String)',),)
```

## 7. Practice Exam Questions (with answers)

> *Original, exam-style questions — not leaked or official exam content.*

**Q1 (MC).** `SELECT length('Cà phê')` returns?
- A. `6`  B. `8`  C. an error  D. `NULL`

**A:** **B. `8`.** `length()` counts bytes; `à` and `ê` are 2 bytes each (UTF-8), so 3 ASCII + 2×2 + 1 = 8.
`lengthUTF8()` returns `6`.

**Q2 (MC).** When does `LowCardinality(String)` most likely *reduce* performance?
- A. 3 distinct values  B. 50 distinct values  C. ~1,000,000 distinct values  D. never

**A:** **C.** High cardinality makes the dictionary large and the indirection cost outweighs savings.

**Q3 (Short).** You insert `'ab'` into `FixedString(4)`. What is stored, and what does `length()` return?

**A:** It is right-padded with two zero bytes giving `'ab\0\0'`; `length()` returns `4` (FixedString always
has exactly `N` bytes).

**Q4 (Short).** Why is `UUID` comparison-only (no arithmetic), and how many bytes does one UUID take?

**A:** `UUID` is stored as `UInt128` (16 bytes) with byte-swapped halves; ClickHouse exposes only comparison
operators because arithmetic on the swapped representation is not meaningful.

**Q5 (MC).** Which declaration is valid?
- A. `Enum8('a'=1,'a'=2)`  B. `Enum8('a'=1,'b'=1)`  C. `Enum8('a'=1,'b'=300)`  D. `Enum8('a'=1,'b'=2)`

**A:** **D.** Names must be unique (rules out A) and codes must be unique and fit `Int8` (rules out B and C).

**Q6 (Short).** Write DDL for `don_hang` where `city`/`product` are LowCardinality and `order_id` is `UInt32`,
then write a query returning revenue per city.

**A:**
```sql
CREATE TABLE don_hang
(
  order_id UInt32, order_time DateTime,
  city LowCardinality(String), product LowCardinality(String),
  quantity UInt8, unit_price UInt32
) ENGINE = MergeTree ORDER BY (city, order_time);

SELECT city, sum(quantity * unit_price) AS revenue FROM don_hang GROUP BY city ORDER BY revenue DESC;
```

## 8. References

- [String type](https://clickhouse.com/docs/en/sql-reference/data-types/string)
- [FixedString](https://clickhouse.com/docs/en/sql-reference/data-types/fixedstring)
- [Enum](https://clickhouse.com/docs/en/sql-reference/data-types/enum)
- [UUID](https://clickhouse.com/docs/en/sql-reference/data-types/uuid)
- [LowCardinality](https://clickhouse.com/docs/en/sql-reference/data-types/lowcardinality)
- [Functions for strings](https://clickhouse.com/docs/en/sql-reference/functions/string-functions)
- Related: [Composite types →](./04-composite-types.md) · [Type conversions →](./06-type-conversions-and-nullable.md)
