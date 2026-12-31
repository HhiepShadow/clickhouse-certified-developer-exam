# 02 — Input Formats

> Module: 06-data-ingestion | Difficulty: Intermediate | Study priority: High

## 1. Concept

ClickHouse reads and writes **tables of rows**, and every such operation is expressed in a
**format**. The format determines how bytes on the wire (or in a file) map to columns. Two families:

- **Text formats** (`CSV`, `TSV`, `JSONEachRow`, `Values`, ...) — human-readable, self-describing
  enough to debug, but larger and slower to parse.
- **Binary formats** (`Native`, `Parquet`, `ORC`, `Avro`, `RowBinary`) — compact and fast; used for
  inter-process transfer and columnar interchange.

The `FORMAT` clause attaches a format to any read or write:

```sql
SELECT * FROM don_hang FORMAT JSONEachRow;
INSERT INTO don_hang FORMAT CSVWithNames <stdin>;
```

The single most important exam distinction: **`Native` is ClickHouse's internal binary format** —
fastest and lossless for ClickHouse↔ClickHouse transfer, but *not* portable to other systems.
`JSONEachRow` is portable and self-describing but slow for large volumes.

## 2. Syntax & Key APIs

| Format | Family | Header option | Typical use |
| --- | --- | --- | --- |
| `CSV` / `CSVWithNames` | Text | `WithNames` adds a header row | Spreadsheet/export data |
| `TSV` / `TSVWithNames` | Text | `WithNames` | Log files, tab-delimited exports |
| `JSONEachRow` | Text | one JSON object per line | App events, portable payloads |
| `JSONCompactEachRow` | Text | arrays instead of objects | Smaller JSON, positional |
| `Values` | Text | — | Literal `VALUES` dumps |
| `Native` | Binary | — | ClickHouse↔ClickHouse transfer |
| `Parquet` / `ORC` | Binary | — | Data-lake / columnar interchange |
| `Avro` | Binary | — | Streaming / Kafka payloads |

The `FORMAT` clause on `INSERT`:

```sql
INSERT INTO don_hang FORMAT JSONEachRow
{"order_id":1,"order_time":"2026-01-01 08:00:00","city":"Ha Noi","product":"Banh mi","quantity":4,"unit_price":25000}
{"order_id":2,"order_time":"2026-01-01 08:30:00","city":"Da Nang","product":"Ca phe","quantity":2,"unit_price":35000}
```

**Schema in format** — some formats carry their own column list, so you can read them without a
pre-declared table using a *schema-in-format* function:

```sql
-- Read a Parquet/CSV stream and let the format define the columns
SELECT * FROM file('data.parquet', Parquet);
SELECT * FROM format(Parquet, (SELECT * FROM source));   -- schema derived from format
```

For text formats, declare the structure with `input(...)` / `structure`:

```sql
SELECT *
FROM input('order_id UInt32, city String, quantity UInt8')  -- structure
FORMAT CSV
1,"Ha Noi",4
```

## 3. Worked Examples

Write the same rows in three formats and compare:

```sql
-- CSVWithNames (portable, larger)
SELECT * FROM don_hang FORMAT CSVWithNames;

-- JSONEachRow (portable, self-describing, slower)
SELECT * FROM don_hang FORMAT JSONEachRow;

-- Native (fastest, ClickHouse-only binary)
SELECT * FROM don_hang FORMAT Native;
```

Round-trip through `Native` (typical for shard/table copy):

```sql
-- On the source node
SELECT * FROM don_hang FORMAT Native > /tmp/don_hang.native

-- On the target node
INSERT INTO don_hang FROM INFILE '/tmp/don_hang.native' FORMAT Native;
```

Parquet interchange (e.g., from Spark / pandas):

```sql
-- Read a Parquet file from the user_files directory
SELECT * FROM file('don_hang.parquet', Parquet);

-- Export to Parquet
SELECT * FROM don_hang INTO OUTFILE 'don_hang.parquet' FORMAT Parquet;
```

## 4. Tips & Tricks

- For ClickHouse→ClickHouse movement, **always prefer `Native`** — smallest payload and no parsing.
- Use `CSVWithNames` (not bare `CSV`) so column order is explicit and robust to schema drift.
- `JSONEachRow` is the friendliest for app-generated events; use `JSONCompactEachRow` to cut size.
- `TSV` is smaller and faster to parse than `CSV` and avoids quoting ambiguity; ideal for logs.
- Set `input_format_*` settings (e.g., `input_format_csv_skip_first_lines`) instead of pre-processing
  files when one setting suffices.
- Compress the stream instead of switching to `Native`: `FORMAT CSVWithNames` over `gzip` is often as
  fast as `Native` uncompressed.

## 5. Common Pitfalls (Exam Traps)

- **Trap: "`Native` is portable."** It is not. Only ClickHouse reads/writes it.
- **Trap: assuming `CSV` has a header.** Plain `CSV` does **not** read a header; use `CSVWithNames`
  (or `CSVWithNamesAndTypes` to also read a type row).
- **Trap: JSON is *parse* vs *object*.** `JSON` is a *parse* of the whole document into one value;
  `JSONEachRow` is *line-delimited*; `JSONCompactEachRow` uses arrays. Mixing them shifts columns.
- **Trap: column order matters for headerless formats.** `CSV`, `TSV`, and `Values` map *positionally*;
  a reordered file silently corrupts data.
- **Trap: `Values` is not a general CSV reader.** It expects SQL-style literals with tuples.
- **Trap: Parquet schema is read from the file, not the table.** A mismatch between file schema and
  target table causes a conversion error, not a silent reorder.

## 6. Hands-on Lab

Compare sizes and round-trip correctness over the `don_hang` table.

```sql
-- 1. Inspect three representations of the same data
SELECT * FROM don_hang FORMAT CSVWithNames LIMIT 3;
SELECT * FROM don_hang FORMAT JSONEachRow LIMIT 3;
SELECT * FROM don_hang FORMAT TSVWithNames LIMIT 3;

-- 2. Round-trip via Native into a clone
CREATE TABLE don_hang_clone AS don_hang;
INSERT INTO don_hang_clone
SELECT * FROM don_hang FORMAT Native;

SELECT count() FROM don_hang_clone;   -- must equal count() FROM don_hang

-- 3. Read a raw text stream with an explicit structure
SELECT *
FROM input('order_id UInt32, city String, quantity UInt8')
FORMAT CSV
9001,"Ha Noi",3
9002,"Da Nang",1;
```

Then via `clickhouse-client` (see [03-bulk-loading-files.md](03-bulk-loading-files.md)):

```bash
clickhouse-client --query "INSERT INTO don_hang FORMAT CSVWithNames" < don_hang.csv
clickhouse-client --query "SELECT * FROM don_hang FORMAT Native" > don_hang.native
```

## 7. Practice Exam Questions (with answers)

> **Exam-style practice questions — not leaked or official exam content.**

**Q1.** Which format is the fastest and lossless for moving data between two ClickHouse servers?
A) `JSONEachRow`  B) `CSV`  C) `Native`  D) `Parquet`
**Answer: C.** `Native` is ClickHouse's internal binary format with no parsing overhead.

**Q2.** You must load a CSV file that *has* a column-name header. Which format?
A) `CSV`  B) `CSVWithNames`  C) `Values`  D) `TSV`
**Answer: B.** `CSVWithNames` consumes the header row; plain `CSV` would misparse it.

**Q3.** What is the difference between `JSONEachRow` and `JSONCompactEachRow`?
A) None  B) `JSONEachRow` uses objects (keys), `JSONCompactEachRow` uses arrays (positional)
C) `JSONCompactEachRow` is binary  D) `JSONEachRow` requires a header
**Answer: B.** Compact variant drops keys and emits positional arrays — smaller and faster.

**Q4.** A file is loaded into the wrong columns and data looks scrambled. Most likely cause?
A) Wrong compression  B) Positional format (CSV/TSV) with a different column order in the file
C) `Native` is not portable  D) Missing `ORDER BY`
**Answer: B.** Headerless positional formats map by position; reordering corrupts data.

**Q5.** Which pair are **binary** formats?
A) `CSV`, `TSV`  B) `Parquet`, `Avro`  C) `Values`, `JSONEachRow`  D) `TSV`, `Native`
**Answer: B.** Both are columnar/serialization binary interchange formats.

**Q6.** To read a stream whose column structure you specify inline without a target table, you use…
A) `SELECT * FROM input(...)`  B) `SELECT ... FORMAT`  C) `INSERT ... VALUES`  D) `system.formats`
**Answer: A.** `input('structure')` binds a structure to an incoming text stream.

**Q7.** When is `Native` a poor choice?
A) Moving data to Postgres  B) Copying between two ClickHouse tables  C) Internal backups of CH data
D) Fast local snapshots
**Answer: A.** `Native` is readable only by ClickHouse, so external systems cannot consume it.

## 8. References

- Official docs: *Formats for input and output data* — `https://clickhouse.com/docs/en/interfaces/formats`
- Official docs: *CSV / TSV / JSONEachRow / Native / Parquet* (see the formats page subsections)
- Official docs: *INFILE / OUTFILE* — `https://clickhouse.com/docs/en/sql-reference/statements/select/into-outfile`
- Related topics: [01-insert-statements.md](01-insert-statements.md), [03-bulk-loading-files.md](03-bulk-loading-files.md)
