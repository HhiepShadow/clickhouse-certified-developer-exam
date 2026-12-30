# Codecs & Compression

> Module: 04-schema-design | Difficulty: Intermediate | Exam weight: Medium–High

## 1. Concept

ClickHouse is a **column store**: each column is stored (and compressed) independently. You can attach a
`CODEC` to any column to shrink on-disk and in-memory bytes, which directly cuts I/O and speeds queries.

Codecs come in two flavours, and they are **chained**:

- **General-purpose** codecs compress the raw byte stream: `NONE`, `LZ4` (default), `ZSTD(level)`, `LZ4HC(level)`.
- **Specialised (preprocessor) codecs** exploit the *shape* of the data before a general codec runs: `Delta`,
  `DoubleDelta`, `Gorilla`, `FPC`, `T64`.

A chain like `CODEC(Delta, ZSTD)` means "apply Delta, then compress its output with ZSTD". The first codec is the
specialised transform; the last is usually a general compressor.

### Matching codec to data

| Data shape | Codec | Why |
| --- | --- | --- |
| Monotonic integer / timestamp | `Delta` | Stores gaps between consecutive values (small, repetitive) |
| Regularly-spaced timestamps | `DoubleDelta` | Stores the *change in gaps* → near-zero runs |
| Slowly-changing float gauges (CPU %, temp) | `Gorilla` | Bit-packs float deltas (used by monitoring TSDBs) |
| Floats where Gorilla is weak | `FPC` | Predicts next float from previous |
| Integers not using full bit-width | `T64` | Strips unused high bits |
| No special pattern | `LZ4` (default) / `ZSTD(level)` | General compression; ZSTD better ratio, more CPU |

`ZSTD` trade-off: higher level → smaller files, more CPU. Level `1`–`3` is a common default; `LZ4` is fastest.

## 2. Syntax & Key APIs

Per-column codec at creation:

```sql
CREATE TABLE don_hang
(
    order_id   UInt32   CODEC(T64, LZ4),
    order_time DateTime CODEC(DoubleDelta, ZSTD(1)),
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8    CODEC(T64, LZ4),
    unit_price UInt32   CODEC(Delta, ZSTD(1))
)
ENGINE = MergeTree
PARTITION BY toYYYYMM(order_time)
ORDER BY (order_time);
```

Default codec for a column (if unspecified) is `LZ4`. Change a codec later:

```sql
ALTER TABLE don_hang MODIFY COLUMN unit_price UInt32 CODEC(ZSTD(3));
```

Set a table-wide default via `CREATE` column list is per column; the general default is a server setting
(`default_compression_codec`, default `LZ4`).

Inspect compressed vs uncompressed sizes per column:

```sql
SELECT column, type,
       formatReadableSize(sum(column_data_compressed_bytes))   AS compressed,
       formatReadableSize(sum(column_data_uncompressed_bytes)) AS uncompressed,
       round(sum(column_data_uncompressed_bytes) /
             nullIf(sum(column_data_compressed_bytes), 0), 2)   AS ratio
FROM system.parts_columns
WHERE table = 'don_hang' AND active
GROUP BY column, type
ORDER BY ratio DESC;
```

## 3. Worked Examples

### 3.1 Timestamps → DoubleDelta

`order_time` is a `DateTime` that increases in regular steps; `DoubleDelta` turns it into almost-constant deltas:

```sql
ALTER TABLE don_hang MODIFY COLUMN order_time DateTime CODEC(DoubleDelta, ZSTD);
```

### 3.2 Monotonic integer → Delta

```sql
ALTER TABLE don_hang MODIFY COLUMN order_id UInt32 CODEC(Delta, LZ4);
```

### 3.3 Gauge floats → Gorilla

```sql
CREATE TABLE metrics (ts DateTime CODEC(DoubleDelta), cpu_usage Float64 CODEC(Gorilla, ZSTD))
ENGINE = MergeTree ORDER BY ts;
```

### 3.4 Small integers → T64

```sql
-- quantity is UInt8 (0-255) but rarely above ~10 → T64 packs the used bit range
ALTER TABLE don_hang MODIFY COLUMN quantity UInt8 CODEC(T64, LZ4);
```

### 3.5 Measure the win

```sql
SELECT formatReadableSize(sum(data_compressed_bytes))   AS compressed,
       formatReadableSize(sum(data_uncompressed_bytes)) AS raw
FROM system.parts WHERE table = 'don_hang' AND active;
```

## 4. Tips & Tricks

- Chain a **specialised** codec with a **general** one: `CODEC(Delta, ZSTD)`, `CODEC(Gorilla, ZSTD)`.
- Use `DoubleDelta` for evenly-spaced time-series timestamps; `Delta` for irregular timestamps/ids.
- `ZSTD(1)` gives most of ZSTD's ratio at low CPU; raise the level only when storage/IO dominates.
- LowCardinality columns already compress well; adding `Delta` is unnecessary.
- Always measure with `system.parts_columns` — a wrong codec can *increase* size (e.g. `T64` on full-range ints).
- `LZ4` is the safe default when you are unsure; switch to `ZSTD` for cold/archival data.

## 5. Common Pitfalls (Exam Traps)

- **Trap:** treating codecs as interchangeable — they are data-shape specific. `Gorilla` on integers is wrong.
- **Trap:** thinking the first codec in a chain is the compressor. The **last** general codec compresses the stream.
- **Trap:** applying `Delta` to a **non-monotonic** column; it can *increase* size.
- **Trap:** `T64` on integers that use their full range — no saving, possible overhead.
- **Trap:** assuming a codec changes query results. Codecs are lossless and query-transparent.
- **Trap:** forgetting `LZ4` is the default; "no codec" is not the default — `NONE` must be explicit.
- **Trap:** using `LZ4HC` expecting ZSTD-level ratios; ZSTD usually wins on ratio.

## 6. Hands-on Lab

```sql
-- 1. Baseline table with default codecs
CREATE TABLE don_hang_plain
(
    order_id UInt32, order_time DateTime, city LowCardinality(String),
    product LowCardinality(String), quantity UInt8, unit_price UInt32
)
ENGINE = MergeTree ORDER BY (order_time);

-- 2. Same table with tuned codecs
CREATE TABLE don_hang_codec
(
    order_id   UInt32   CODEC(Delta, LZ4),
    order_time DateTime CODEC(DoubleDelta, ZSTD(1)),
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8    CODEC(T64, LZ4),
    unit_price UInt32   CODEC(Delta, ZSTD(1))
)
ENGINE = MergeTree ORDER BY (order_time);

INSERT INTO don_hang_plain
SELECT order_id, order_time, city, product, quantity, unit_price
FROM file('don_hang.csv', 'CSVWithNames',
          'order_id UInt32, order_time DateTime, city String, product String, quantity UInt8, unit_price UInt32');
INSERT INTO don_hang_codec SELECT * FROM don_hang_plain;

-- 3. Compare per-column sizes
SELECT 'plain' AS variant, column,
       formatReadableSize(sum(column_data_compressed_bytes)) AS compressed
FROM system.parts_columns WHERE table = 'don_hang_plain' AND active
GROUP BY column
UNION ALL
SELECT 'codec' AS variant, column,
       formatReadableSize(sum(column_data_compressed_bytes)) AS compressed
FROM system.parts_columns WHERE table = 'don_hang_codec' AND active
GROUP BY column
ORDER BY column, variant;
```

## 7. Practice Exam Questions (with answers)

> Exam-style questions written for study — not leaked or official exam content.

**Q1. What is the default general-purpose codec in ClickHouse?**
A. `NONE`  B. **`LZ4`**  C. `ZSTD`  D. `Delta`
**Answer: B.**

**Q2. Which codec suits regularly-spaced timestamps?**
A. `Gorilla`  B. `T64`  C. **`DoubleDelta`**  D. `FPC`
**Answer: C.**

**Q3. Which codec is designed for slowly-changing float gauges?**
A. `Delta`  B. **`Gorilla`**  C. `T64`  D. `NONE`
**Answer: B.**

**Q4. In `CODEC(Delta, ZSTD)`, what does each part do?**
A. Both compress.  B. **`Delta` transforms, `ZSTD` compresses the transformed stream.**  C. `ZSTD` transforms.
D. They are contradictory.
**Answer: B.**

**Q5. Which codec strips unused high bits from integers?**
A. `Delta`  B. `Gorilla`  C. **`T64`**  D. `DoubleDelta`
**Answer: C.**

**Q6. Where do you see a column's compressed vs uncompressed size?**
A. `system.tables`  B. **`system.parts_columns`**  C. `system.metrics`  D. `system.processes`
**Answer: B.**

**Q7. Applying `Delta` to a non-monotonic column most likely …**
A. always shrinks it.  B. **may increase its size.**  C. corrupts data.  D. changes query results.
**Answer: B.**

**Q8. Which codec gives the best compression ratio (at higher CPU)?**
A. `NONE`  B. `LZ4`  C. **`ZSTD` (higher level)**  D. `T64`
**Answer: C.**

## 8. References

- [Compression codecs](https://clickhouse.com/docs/en/sql-reference/statements/create/table#column_compression_codec)
- [Generic / specialized codecs](https://clickhouse.com/docs/en/sql-reference/statements/create/table#codecs)
- See also: [Skip Indexes](03-skip-indexes.md) · [Query Optimization](../05-querying/09-query-optimization.md)
