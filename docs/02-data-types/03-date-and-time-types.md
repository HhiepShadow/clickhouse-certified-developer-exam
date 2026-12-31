# Date, DateTime & DateTime64
> Module: 02-data-types | Difficulty: Intermediate | Study priority: High

## 1. Concept

ClickHouse separates **calendar dates** (`Date`, `Date32`) from **timestamps** (`DateTime`, `DateTime64`).
All are simple fixed-width integers under the hood:

- `Date` stores the **number of days** since `1970-01-01` as a `UInt16`.
- `Date32` stores days as an `Int32`, allowing a much wider range.
- `DateTime` stores **Unix epoch seconds** as a `UInt32`.
- `DateTime64(p)` stores **ticks of 10^-p seconds** as an `Int64`.

Every `DateTime`/`DateTime64` value is a **UTC instant**. The optional **timezone** argument is *column
metadata* that only controls how strings are parsed on INSERT and printed on SELECT — it does not change the
stored integer. Out-of-range values are **clamped** (not rejected) on INSERT.

## 2. Syntax & Key APIs

```sql
Date                    -- 2 bytes, days since 1970-01-01, [1970-01-01, 2149-06-06]
Date32                  -- 4 bytes, wider range (classic docs: [1900-01-01, 2299-12-31])
DateTime                -- 4 bytes, epoch seconds, [1970-01-01 00:00:00, 2106-02-07 06:28:15]
DateTime('UTC')         -- same storage + a timezone for parse/print
DateTime64(3)           -- 8 bytes, millisecond precision (p = 0..9)
DateTime64(6, 'UTC')    -- microseconds, with timezone
```

| Type | Size | Resolution | Range |
| --- | --- | --- | --- |
| `Date` | 2 B | 1 day | `1970-01-01` … `2149-06-06` |
| `Date32` | 4 B | 1 day | wider (≈ `1900`…`2299`, extended in newer builds) |
| `DateTime` | 4 B | 1 second | `1970-01-01 00:00:00` … `2106-02-07 06:28:15` |
| `DateTime64(p)` | 8 B | `10^-p` s | ticks-based `Int64` range |

Core constructors and helpers:

```sql
today()  yesterday()  now()
toDate('2026-12-29')            toDate32('2026-12-29')
toDateTime('2026-12-29 10:30:00')          toDateTime(x, 'Asia/Ho_Chi_Minh')
toDateTime64('2026-12-29 10:30:00.123', 3)
toUnixTimestamp(dt)  toDate(x)  toStartOfDay(dt)
toStartOfYear(dt)  toStartOfQuarter(dt)  toStartOfMonth(dt)  toStartOfWeek(dt)
toStartOfHour(dt)  toStartOfMinute(dt)   toStartOfInterval(dt, INTERVAL 15 MINUTE)
toYYYYMM(dt)  toYYYYMMDD(dt)  toDayOfWeek(dt)  toHour(dt)
formatDateTime(dt, '%Y-%m-%d %H:%i:%S')   parseDateTime(s, '%Y-%m-%d')
dateDiff('day', a, b)      addDays(dt, 7)  addHours(dt, 3)
toTimezone(dt, 'UTC')      timezone(dt)
```

## 3. Worked Examples

```sql
-- Sizes and types
SELECT byteSize(toDate('2026-01-01'))          AS d_bytes,    -- 2
       byteSize(toDate32('2026-01-01'))        AS d32_bytes,  -- 4
       byteSize(toDateTime('2026-01-01 00:00:00'))    AS dt_bytes,   -- 4
       byteSize(toDateTime64('2026-01-01 00:00:00', 3)) AS dt64_bytes; -- 8

-- The timezone is metadata: the stored epoch is identical
SELECT toDateTime('2026-01-01 00:00:00')                       AS no_tz,
       toDateTime('2026-01-01 00:00:00', 'Asia/Ho_Chi_Minh')   AS hcm,
       toUnixTimestamp(no_tz) AS epoch;

-- Integer timestamps are first-class
SELECT toDateTime(1767139200) AS from_epoch;

-- Clamping: out-of-range values are clamped, not rejected
SELECT toDate('2200-01-01')                  AS clamped_date,   -- 2149-06-06
       toDateTime('2200-01-01 00:00:00')     AS clamped_dt;     -- 2106-02-07 06:28:15

-- Bucketing the sample dataset
SELECT toStartOfMonth(order_time) AS month, sum(quantity * unit_price) AS revenue
FROM don_hang
GROUP BY month
ORDER BY month;

-- Interval arithmetic
SELECT toDate('2026-01-31') + INTERVAL 1 MONTH AS next_month;
SELECT dateDiff('day', toDate('2026-01-01'), toDate('2026-01-31')) AS days; -- 30
```

## 4. Tips & Tricks

- **Store timestamps at the resolution you query.** `DateTime` (4 B) if seconds suffice; `DateTime64(3)` for
  event/log ordering with millisecond precision.
- **Always pass an explicit timezone** for user-facing timestamps (`DateTime('Asia/Ho_Chi_Minh')`) so parse
  and print are deterministic; keep UTC columns for internal analytics.
- Use **`toStartOfInterval(dt, INTERVAL n UNIT)`** for arbitrary buckets (5 min, 15 min, 1 hour).
- `interval` values (`INTERVAL 1 DAY`) are the idiomatic way to shift dates; they are *not* numbers.
- For daily partitioning, `toYYYYMM(dt)` (monthly) is coarser and safer than `toYYYYMMDD(dt)`.
- `toUnixTimestamp()` converts any date/time to epoch seconds — handy for interop with other systems.

## 5. Common Pitfalls (Exam Traps)

- **Timezone does not change stored data.** Two rows with the same instant store the same `UInt32`; only the
  printed string differs. Comparing across timezones gives the same result.
- **Out-of-range values clamp silently.** Inserting `2200-01-01` into `Date` stores `2149-06-06` — no error.
- **`DateTime` max is 2106-02-07**, not 2038 and not 9999. If you need far-future dates, use `DateTime64`.
- **`Date` (2 B) ≠ `Date32` (4 B).** Pick `Date32` only when the range genuinely exceeds `Date`.
- **`addMonths`/intervals are not commutative** with month-ends: `2026-01-31 + INTERVAL 1 MONTH` is not
  `2026-02-31`. Expect clamping to end-of-month.
- **Don't store day-granular data in `DateTime64`** — you pay 8 bytes and lose nothing but storage.

## 6. Hands-on Lab

```sql
-- 1. Declare a table with a timezone-aware column and a day column
CREATE TABLE don_hang_ts
(
    order_id   UInt32,
    order_time DateTime('Asia/Ho_Chi_Minh'),
    day        Date DEFAULT toDate(order_time),
    city       LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
) ENGINE = MergeTree
PARTITION BY toYYYYMM(order_time)
ORDER BY (city, order_time);

-- 2. Hourly demand profile (typical for F&B)
SELECT toStartOfHour(order_time) AS hour_bucket,
       sum(quantity)             AS units
FROM don_hang_ts
GROUP BY hour_bucket
ORDER BY hour_bucket;

-- 3. Conversion between epochs and timestamps
SELECT toUnixTimestamp('2026-12-29 00:00:00') AS epoch,
       toDateTime(toUnixTimestamp('2026-12-29 00:00:00')) AS back;
```

Python:

```python
q = client.query("SELECT toStartOfDay(order_time) AS d, count() FROM don_hang GROUP BY d ORDER BY d")
print(q.column_names, q.result_set[:3])
```

## 7. Practice Exam Questions (with answers)

> *Original, exam-style questions — not leaked or official exam content.*

**Q1 (MC).** How many bytes does one `DateTime` value occupy, and what range does it cover?
- A. 8 B, until 9999  B. 4 B, until 2106-02-07  C. 2 B, until 2149-06-06  D. 8 B, until 2106

**A:** **B.** `DateTime` is 4 bytes (epoch seconds) with range up to `2106-02-07 06:28:15`.

**Q2 (MC).** You insert `'2200-01-01'` into a `Date` column. What happens?
- A. Insert fails  B. It is stored as `NULL`  C. It is clamped to `2149-06-06`  D. It wraps to 1970

**A:** **C.** Out-of-range dates are clamped to the type's maximum, without an error.

**Q3 (Short).** Two columns, `t1 DateTime` and `t2 DateTime('Asia/Ho_Chi_Minh')`, receive the same instant.
Are their stored values equal? Explain.

**A:** Yes. The timezone is column metadata affecting only parsing/printing; the stored epoch (`UInt32`) is
identical, so comparisons match.

**Q4 (Short).** Write a query returning the number of orders per month for `don_hang`.

**A:**
```sql
SELECT toStartOfMonth(order_time) AS m, count() AS orders
FROM don_hang GROUP BY m ORDER BY m;
```

**Q5 (MC).** Which type stores millisecond precision in 8 bytes?
- A. `DateTime`  B. `Date32`  C. `DateTime64(3)`  D. `DateTime64(9)`

**A:** **C.** `DateTime64(3)` = milliseconds; `DateTime64(9)` = nanoseconds (also 8 bytes, but not ms).

**Q6 (Short).** Convert a `DateTime64(6)` value to epoch seconds.

**A:** `SELECT toUnixTimestamp(ts) FROM t;` (truncates sub-second part).

## 8. References

- [Date / Date32](https://clickhouse.com/docs/en/sql-reference/data-types/date)
- [DateTime](https://clickhouse.com/docs/en/sql-reference/data-types/datetime)
- [DateTime64](https://clickhouse.com/docs/en/sql-reference/data-types/datetime64)
- [Date & time functions](https://clickhouse.com/docs/en/sql-reference/functions/date-time-functions)
- Repo: [time-series date/time guide](https://clickhouse.com/docs/guides/use-cases/real-time-analytics/time-series/date-time-data-types)
- Related: [Numeric types](./01-numeric-types.md) · [Type conversions →](./06-type-conversions-and-nullable.md)
