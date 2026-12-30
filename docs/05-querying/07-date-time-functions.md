# Date & Time Functions

> Module: 05-querying | Difficulty: Intermediate | Exam weight: High

## 1. Concept

ClickHouse stores dates and times as `Date`, `Date32`, `DateTime`, `DateTime64(n)`, and time intervals as
`Interval`. Date/time functions are essential for **bucketing** (grouping by hour/day/month), **filtering**
(range pruning), **formatting**, **arithmetic** (add intervals), and **time-zone conversion**.

Key types:

- `Date` — day precision (UInt16 days since epoch).
- `Date32` — extended date range.
- `DateTime` — second precision; carries a **time zone**.
- `DateTime64(n)` — sub-second precision (up to nanoseconds).

Bucketing usually combines `toStartOf*` (or `toYYYYMM`) with `GROUP BY`, which aligns with `PARTITION BY` so
filters prune partitions.

## 2. Syntax & Key APIs

Current time and truncation:

```sql
SELECT now(), today(), yesterday();

SELECT
    toStartOfHour(now())   AS hour_start,
    toStartOfDay(now())    AS day_start,
    toStartOfMonth(now())  AS month_start,
    toStartOfWeek(now())   AS week_start,       -- depends on mode
    toStartOfYear(now())   AS year_start,
    toStartOfInterval(now(), INTERVAL 15 MINUTE) AS quarter_hour;
```

Calendar keys and parts:

```sql
SELECT
    toYYYYMM(dt)      AS ym,       -- 202601
    toYYYYMMDD(dt)    AS ymd,      -- 20260101
    toYear(dt)        AS y, toMonth(dt) AS m, toDayOfMonth(dt) AS d,
    toDayOfWeek(dt)   AS dow,      -- 1=Mon .. 7=Sun
    toHour(dt) AS h, toMinute(dt) AS mi;
```

Formatting, diffing, arithmetic, time zones:

```sql
SELECT formatDateTime(now(), '%Y-%m-%d %H:%M:%S') AS formatted;

SELECT dateDiff('day',   toDate('2026-01-01'), toDate('2026-02-01')) AS days,
       dateDiff('hour',  toDateTime('2026-01-01 00:00:00'),
                         toDateTime('2026-01-02 06:00:00'))         AS hours;

SELECT date_trunc('month', now()) AS truncated;         -- alias for toStartOfInterval

SELECT now() + INTERVAL 1 DAY  AS plus_day,
       now() - INTERVAL 2 HOUR AS minus_2h,
       addDays(today(), 7)     AS plus_week;

SELECT toTimeZone(now(), 'UTC')                          AS utc,
       toDateTime('2026-01-01 08:00:00', 'Asia/Ho_Chi_Minh') AS hcm,
       toUnixTimestamp(now())  AS epoch,
       fromUnixTimestamp(1735689600) AS from_epoch;
```

## 3. Worked Examples

### 3.1 Revenue per month

```sql
SELECT toStartOfMonth(order_time) AS month,
       sum(quantity * unit_price)  AS revenue
FROM don_hang
GROUP BY month
ORDER BY month;
```

### 3.2 Revenue per hour of day (heat-map)

```sql
SELECT toHour(order_time) AS hour, count() AS orders
FROM don_hang GROUP BY hour ORDER BY hour;
```

### 3.3 Filter with interval arithmetic

```sql
SELECT count()
FROM don_hang
WHERE order_time >= today() - INTERVAL 7 DAY;
```

### 3.4 dateDiff

```sql
SELECT order_id,
       dateDiff('day', order_time, now()) AS age_days
FROM don_hang
ORDER BY age_days DESC LIMIT 5;
```

### 3.5 Format and time zone

```sql
SELECT formatDateTime(order_time, '%Y-%m-%d %H:%i') AS pretty,
       toTimeZone(order_time, 'UTC')                 AS in_utc
FROM don_hang LIMIT 5;
```

## 4. Tips & Tricks

- Use `toStartOf*` (or `toYYYYMM`) in `GROUP BY` so the same expression can drive `PARTITION BY` pruning.
- `date_trunc('unit', dt)` is a readable alias for `toStartOfInterval(dt, INTERVAL 1 unit)`.
- Interval arithmetic (`ts + INTERVAL n UNIT`) is clearer than `addX` functions and composes well.
- `dateDiff('unit', start, end)` replaces deprecated `*Between` functions.
- Always pass an explicit time zone to `toDateTime`/`toTimeZone` when data crosses zones.
- `toDayOfWeek` is ISO-style (Monday = 1) by default; pass a `mode` argument to change it.
- Filter with `order_time >= X AND order_time < Y` (half-open) for clean partition pruning.

## 5. Common Pitfalls (Exam Traps)

- **Trap:** `DateTime` values are **time-zone aware**; comparing across zones without conversion gives wrong results.
- **Trap:** `toDateTime(date)` uses the **server time zone** if none is given.
- **Trap:** `dateDiff` argument order is `(unit, start, end)` returning `end - start`.
- **Trap:** using `BETWEEN` with day-granularity on a `DateTime` can exclude the last day's partial time — prefer `>=`/`<`.
- **Trap:** `toStartOfWeek` default week start depends on the function's `mode`; verify for your region.
- **Trap:** `now()` is evaluated once per query (constants), not per row; use the column for per-row times.
- **Trap:** mixing `Date` and `DateTime` in comparisons can force casts; keep types consistent.
- **Trap:** `formatDateTime` uses `%i` for minutes, `%M` for month name — easy to swap.

## 6. Hands-on Lab

```sql
-- 0. Base data
CREATE TABLE don_hang
(
    order_id UInt32, order_time DateTime, city LowCardinality(String),
    product LowCardinality(String), quantity UInt8, unit_price UInt32
) ENGINE = MergeTree
PARTITION BY toYYYYMM(order_time)
ORDER BY (city, product, order_time);

INSERT INTO don_hang
SELECT order_id, order_time, city, product, quantity, unit_price
FROM file('don_hang.csv', 'CSVWithNames',
          'order_id UInt32, order_time DateTime, city String, product String, quantity UInt8, unit_price UInt32');

-- 1. Daily revenue
SELECT toStartOfDay(order_time) AS day, sum(quantity * unit_price) AS revenue
FROM don_hang GROUP BY day ORDER BY day;

-- 2. Orders by hour of day
SELECT toHour(order_time) AS h, count() AS orders
FROM don_hang GROUP BY h ORDER BY h;

-- 3. Last 7 days
SELECT count() FROM don_hang WHERE order_time >= today() - INTERVAL 7 DAY;

-- 4. Formatting + time zone
SELECT formatDateTime(order_time, '%Y-%m-%d %H:%i') AS pretty,
       toTimeZone(order_time, 'UTC') AS utc
FROM don_hang ORDER BY order_time LIMIT 5;
```

## 7. Practice Exam Questions (with answers)

> Exam-style questions written for study — not leaked or official exam content.

**Q1. Which function returns the first day of the current month?**
A. `toMonth(now())`.  B. **`toStartOfMonth(now())`.**  C. `toYYYYMM(now())`.  D. `date_trunc('day', now())`.
**Answer: B.**

**Q2. `dateDiff('day', '2026-01-01', '2026-02-01')` returns …**
A. `1`.  B. `30`.  C. **`31`.**  D. `32`.
**Answer: C.**

**Q3. Which returns `202601` for January 2026?**
A. `toYYYYMMDD(dt)`.  B. **`toYYYYMM(dt)`.**  C. `toMonth(dt)`.  D. `formatDateTime(dt, '%Y%m%d')`.
**Answer: B.**

**Q4. How do you add one day to a `DateTime`?**
A. `dt + 1`.  B. `dateAdd(dt, 1)`.  C. **`dt + INTERVAL 1 DAY`.**  D. `dt.addDay()`.
**Answer: C.**

**Q5. Which converts a `DateTime` to a different zone?**
A. `toDateTime(dt)`.  B. **`toTimeZone(dt, 'UTC')`.**  C. `timeZone(dt)`.  D. `convert(dt)`.
**Answer: B.**

**Q6. `toDayOfWeek` by default returns …**
A. 0=Mon.  B. **1=Mon .. 7=Sun.**  C. 0=Sun.  D. a name.
**Answer: B.**

**Q7. Which is a readable alias for `toStartOfInterval(dt, INTERVAL 1 MONTH)`?**
A. `toMonth`.  B. **`date_trunc('month', dt)`.**  C. `toYYYYMM`.  D. `round_month`.
**Answer: B.**

**Q8. To prune time partitions, the filter should be …**
A. `WHERE city = 'x'`.  B. **`WHERE order_time >= X AND order_time < Y`.**  C. `WHERE toHour(order_time) = 8`.
D. `WHERE rand() > 0.5`.
**Answer: B.**

## 8. References

- [Date and time functions](https://clickhouse.com/docs/en/sql-reference/functions/date-time-functions)
- [Parsing/formatting dates](https://clickhouse.com/docs/en/sql-reference/functions/type-conversion-functions)
- See also: [Partitioning](../04-schema-design/02-partitioning.md) · [Aggregations](02-aggregations.md)
