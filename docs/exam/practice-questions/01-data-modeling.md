# Practice Bank 01 — Data Modeling & Types

> 10 **original, exam-style** questions (not real exam content). Topics: types, `Nullable`,
> `LowCardinality`, `Enum`, composite types, schema design.
> Cover the answer, attempt it, then compare.

---

### Q1. Which type is the best choice for a currency amount such as `199.99`?

A. `Float32`
B. `Float64`
C. `Decimal64(2)`
D. `String`

**Answer:** **C. `Decimal64(2)`**
Binary floating-point (`Float32`/`Float64`) cannot represent most decimal fractions exactly
(`0.1 + 0.2 != 0.3`), so sums drift. `Decimal(P,S)` stores an exact scaled integer.
`Decimal64(2)` gives 2 decimal places — appropriate for money. `String` is flexible but forces
casts and loses numeric aggregation.

---

### Q2. What is the difference between `Nullable(String)` and `String`?

A. No difference; `Nullable` is just documentation
B. `Nullable` stores an extra null-map and cannot be used in the `ORDER BY`/primary key by default
C. `Nullable` is always faster
D. `String` cannot hold empty strings

**Answer:** **B.** `Nullable(T)` wraps a type with a separate null-mask column, adding storage
and a branch on every access. Crucially, a `Nullable` column **cannot** be part of `ORDER BY`/
`PRIMARY KEY` unless `allow_nullable_key = 1`, because `NULL` ordering is ambiguous. Prefer a
sentinel default (e.g. `''` or `0`) for key columns.

---

### Q3. You have a `city` column with only ~30 distinct values across billions of rows. What
should you declare?

A. `String`
B. `LowCardinality(String)`
C. `Nullable(String)`
D. `Enum8` with 30 labels

**Answer:** **B. `LowCardinality(String)`.** Few-unique columns benefit from dictionary encoding
— ClickHouse stores an integer index into a per-part dictionary, dramatically shrinking storage
and speeding comparisons. Do **not** apply `LowCardinality` to high-cardinality columns (e.g.
`user_id`), where the dictionary overhead hurts. `Enum8` caps at 255 named values and is
excellent when the set is fixed and small, but is more rigid.

---

### Q4. (Short answer) Why should the primary key be declared on the *most-filtered* columns
first, and what is the consequence of a poor choice?

**Answer:** ClickHouse's primary index is **sparse** — it stores one mark per granule (default
8192 rows), not per row. A query can only skip granules if the leading key columns match the
filter's sort order. Putting the most selective / most-filtered column first lets the engine
prune large ranges of data. If the key order does not match the query's predicates, ClickHouse
must scan all granules (a full scan), so a "primary key" that never matches your filters gives
almost no benefit.

---

### Q5. Which statement about `Date`, `Date32`, `DateTime`, and `DateTime64` is correct?

A. `Date` stores a Unix timestamp
B. `DateTime` stores seconds since the Unix epoch and supports a time zone
C. `DateTime64` loses sub-second precision
D. `Date32` cannot store dates before 1970

**Answer:** **B.** `Date` = calendar date (days, 1970–2149), `Date32` extends the range (and
supports pre-1970 dates), `DateTime` = second resolution with an optional time zone
(`DateTime('UTC')`), and `DateTime64(P)` adds sub-second precision up to P=9. `DateTime64` adds
precision rather than losing it.

---

### Q6. What does the following query return, and why?

```sql
SELECT toUInt8(300);
```

A. `300`
B. `44`
C. An error
D. `NULL`

**Answer:** **B. `44`.** `toUInt8` truncates to the low 8 bits: `300 mod 256 = 44`. Casting
functions like `toUInt8` silently wrap/truncate; use `accurateCast` or `accurateCastOrNull` when
you need overflow to raise an error or return `NULL` instead.

---

### Q7. Which declaration best models an event where the `referrer` may legitimately be absent
for direct traffic, and the column is heavily filtered *and* used in `ORDER BY`?

A. `referrer Nullable(String)` in `ORDER BY`
B. `referrer String DEFAULT ''` in `ORDER BY`
C. `referrer Nullable(String)` not in `ORDER BY`
D. `referrer Array(String)`

**Answer:** **B.** Because `Nullable` cannot be in the sorting key by default, model "absent" as
an empty/`''` sentinel with a default so the column can participate in `ORDER BY`/primary key.
This keeps the key usable and avoids the null-map overhead. (Option A is invalid without
`allow_nullable_key`; D is a different data shape entirely.)

---

### Q8. (Short answer) When would you choose `Enum8`/`Enum16` over `LowCardinality(String)`?

**Answer:** Choose `Enum8`/`Enum16` when the value set is **fixed, small, and known at schema
time** (e.g. `status` ∈ {`new`,`active`,`closed`}). Enums are stored as compact integers, allow
ordered comparison, and reject unknown values at insert time (unless the value is cast). Choose
`LowCardinality(String)` when the values come from data and the set is not known in advance but
is still low-cardinality, since it adapts automatically. Enums cap at 255 (`Enum8`) / 65535
(`Enum16`) named values.

---

### Q9. Which is the correct way to store a list of tags per row?

A. A comma-separated `String`
B. `Array(String)`
C. `LowCardinality(String)`
D. `Map(String, String)`

**Answer:** **B. `Array(String)`.** Arrays are natively supported, indexable, and work with
`arrayJoin`, `arrayFilter`, `has`, and `groupArray`. A delimited `String` forces parsing and
breaks efficient filtering. `Map` is for key→value pairs, not an ordered list; `LowCardinality`
is a storage wrapper, not a collection.

---

### Q10. (Short answer) A colleague declares every optional column as `Nullable`. Give two
concrete performance/semantics reasons this is a poor default, and the recommended alternative.

**Answer:** (1) **Storage & CPU**: each `Nullable` column adds a null-map byte per row and forces
null-checks on read, inflating size and slowing scans; it also blocks efficient aggregation
because aggregates must handle `NULL`. (2) **Key restrictions**: `Nullable` columns cannot be
used in `ORDER BY`/primary key (without `allow_nullable_key`), so key filtering/optional columns
are compromised. **Alternative**: model absence with a meaningful default/sentinel (`0`, `''`,
a far-future/epoch date, or an `'unknown'` enum member) and reserve `Nullable` for cases where
"NULL vs a real value" is a genuine, query-relevant distinction.

---

## Answer key summary

| Q | Answer |
| --- | --- |
| 1 | C — `Decimal64(2)` for exact money |
| 2 | B — `Nullable` adds a null-map, blocked in keys by default |
| 3 | B — `LowCardinality(String)` for few-unique columns |
| 4 | Sparse index; leading key must match filters to prune |
| 5 | B — `DateTime` = epoch seconds (+ time zone) |
| 6 | B — wraps to 44 (`300 mod 256`) |
| 7 | B — sentinel default beats `Nullable` in a key |
| 8 | Fixed known value set → `Enum8/16` |
| 9 | B — `Array(String)` |
| 10 | Null-map cost + key restriction; use sentinels |

---

[← Practice index](README.md) · [Next: Table engines →](02-table-engines.md)
