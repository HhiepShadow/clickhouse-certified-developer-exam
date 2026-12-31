# Module 02 — Data Types

> Study priority: **High** (part of "Data modeling & types"). Difficulty: Beginner → Advanced.

## Overview

ClickHouse types are **explicit, columnar, and strongly typed**. Unlike many OLTP databases, the type you
pick directly controls storage size, compression, and query speed. There is no hidden row overhead: every
column is a separate file on disk, so a `UInt8` column costs 1 byte per row and a `String` costs the length
of the bytes plus offsets.

This module covers **every data-type family** the exam tests — numeric, string, date/time, composite
(array/map/tuple/nested/JSON), and special types (Nullable, Nothing, Interval, AggregateFunction, IP, geo,
Domain) — plus the rules for casting between them and how `Nullable` propagates.

Schema design (ORDER BY, partitions, codecs, skip indexes) is covered separately in
[Module 04 — Schema Design](../04-schema-design/README.md); here we focus on **choosing and manipulating
types correctly**.

## Learning objectives

By the end of this module you can:

- Pick the **narrowest** numeric/string/date type that fits the data and explain the trade-offs.
- Explain **overflow semantics** for integers (`wrap-around`) and `Decimal` (`DECIMAL_OVERFLOW` exception).
- Use `String`, `FixedString(N)`, `Enum8/16`, `UUID`, and `LowCardinality(String)` correctly and know when
  `LowCardinality` **hurts**.
- Store and manipulate timezones with `DateTime([tz])` / `DateTime64(p, [tz])` and use the common
  `toStartOf*` family.
- Nest types: `Array`, `Tuple`, `Map`, `Nested`, and the native `JSON` type.
- Reason about `Nullable`, `Nothing`, `Interval`, `AggregateFunction`, `IPv4/IPv6`, geo types, and `Domain`.
- Cast safely with `CAST`, `::`, `to<Type>()`, and `accurateCast`, and avoid `Nullable` in keys.

## Topics

| File | Description |
| --- | --- |
| [01-numeric-types.md](./01-numeric-types.md) | `Int8..Int256`, `UInt8..UInt256`, `Float32/64`, `Decimal*`, `Bool`, overflow rules |
| [02-string-types.md](./02-string-types.md) | `String`, `FixedString(N)`, `Enum8/16`, `UUID`, `LowCardinality(String)`, encoding |
| [03-date-and-time-types.md](./03-date-and-time-types.md) | `Date`, `Date32`, `DateTime([tz])`, `DateTime64(p,[tz])`, `toStartOf*` |
| [04-composite-types.md](./04-composite-types.md) | `Array(T)`, `Tuple`, `Map(K,V)`, `Nested`, JSON / `Object('json')` |
| [05-special-types.md](./05-special-types.md) | `Nullable`, `Nothing`, `Interval`, `AggregateFunction`, `IPv4/6`, geo, `Domain` |
| [06-type-conversions-and-nullable.md](./06-type-conversions-and-nullable.md) | `CAST`, `::`, `to<Type>()`, `accurateCast`, coercion, Nullable propagation |

## Hands-on labs

Every lab runs against the repo's ClickHouse Cloud instance (HTTPS `8443`) using `clickhouse_connect` and
the sample dataset [`don_hang.csv`](../../don_hang.csv). The end-to-end lab at the bottom of each topic file
uses the same 6 columns:

| Column | Type | Note |
| --- | --- | --- |
| `order_id` | `UInt32` | fits `UInt32` range |
| `order_time` | `DateTime` | second precision |
| `city` | `LowCardinality(String)` | low cardinality |
| `product` | `LowCardinality(String)` | low cardinality |
| `quantity` | `UInt8` | 0..255 |
| `unit_price` | `UInt32` | VND, fits `UInt32` |

## Exam checklist

- [ ] I can name the exact byte size and range of `Int8/16/32/64`, `UInt8/16/32/64`.
- [ ] I know integer overflow **wraps** and `Decimal` overflow **throws** `DECIMAL_OVERFLOW`.
- [ ] I can explain when `LowCardinality` helps (< ~100k distinct values) and when it hurts.
- [ ] I know `Date` = 2 bytes, `DateTime` = 4 bytes, `DateTime64` = 8 bytes.
- [ ] I can read/write `Array`, `Map`, `Tuple`, `Nested`, and native `JSON` values.
- [ ] I know `Nullable(T)` cannot be a fast key and why to prefer `DEFAULT` values.
- [ ] I can cast with `to<Type>()`, `::`, and `accurateCast` and predict the result type.
- [ ] I can do the practice questions in each topic file without notes.
