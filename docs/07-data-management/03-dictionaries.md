# 03 — Dictionaries

> Module: 07-data-management | Difficulty: Advanced | Exam weight: High

## 1. Concept

A **dictionary** is a key→value (or key→attributes) mapping that ClickHouse keeps in memory (or on
disk) for **ultra-fast lookups**. It is the idiomatic alternative to a `JOIN` when you repeatedly
enrich a fact table with a small dimension table.

Two pieces define a dictionary:

1. **Source** — where the attributes come from (a ClickHouse table, CSV file, HTTP URL, MySQL, another
   ClickHouse, ...).
2. **Layout** — how it is stored in memory (flat array, hash map, cache, trie, ...).

And one access API: **`dictGet('dict', 'attr', key)`** (plus `dictGetOrDefault`, `dictHas`,
`dictGetHierarchy`).

The exam tests the **layout choices** and the ability to **define a dictionary in DDL** over a table
source and query it.

## 2. Syntax & Key APIs

DDL dictionary over a ClickHouse table source:

```sql
CREATE DICTIONARY city_dim (
    city_id   UInt32,
    city_name String,
    region    String
)
PRIMARY KEY city_id
SOURCE(CLICKHOUSE(
    host '<host>' user '<user>' password '<password>'
    table 'cities' db 'default'
))
LAYOUT(HASHED())
LIFETIME(MIN 300 MAX 600);
```

Lookup functions:

```sql
dictGet('city_dim', 'region', toUInt32(1))              -- key present, else default/exception
dictGetOrDefault('city_dim', 'region', toUInt32(1), 'unknown')
dictHas('city_dim', toUInt32(1))                        -- 1 / 0
```

Layout reference:

| Layout | Best for |
| --- | --- |
| `FLAT()` | Small dictionary (up to ~100k keys), numeric key, fastest |
| `HASHED()` | Larger dictionary, numeric key, in-memory hash |
| `SPARSE_HASHED()` | Memory-efficient hashed; slower but smaller |
| `RANGE_HASHED()` | Attribute valid over a time range (e.g., prices over dates) |
| `CACHE()` | Caches source lookups with LRU; for big/far sources |
| `COMPLEX_KEY_HASHED()` | Non-numeric / composite keys (e.g., `(String, UInt64)`) |
| `IP_TRIE()` | CIDR / IP-prefix → attribute mapping |

Source reference: `CLICKHOUSE`, `FILE` (CSV/TSV), `HTTP`, `MYSQL`, `POSTGRESQL`, `EXECUTABLE`, and
`INMEMORY`/`COMPLEX_KEY_*` combinations. `LIFETIME` sets refresh cadence.

## 3. Worked Examples

Create a lookup table, load it, and define a dictionary over it:

```sql
CREATE TABLE cities (
    city_id   UInt32,
    city_name String,
    region    String
) ENGINE = MergeTree ORDER BY city_id;

INSERT INTO cities VALUES
    (1, 'Ha Noi', 'North'),
    (2, 'Da Nang', 'Central'),
    (3, 'TP HCM', 'South');

CREATE DICTIONARY city_dim (
    city_id   UInt32,
    city_name String,
    region    String
)
PRIMARY KEY city_id
SOURCE(CLICKHOUSE(host '<host>' user '<user>' password '<password>'
                  table 'cities' db 'default'))
LAYOUT(FLAT())
LIFETIME(MIN 300 MAX 600);
```

Enrich the fact table:

```sql
SELECT
    d.city_name,
    dictGetOrDefault('city_dim', 'region',
                     toUInt32(city_id), 'unknown') AS region,
    count() AS orders
FROM don_hang_stream AS d
GROUP BY city_name, region;
```

Range dictionary (price valid over a date range):

```sql
CREATE DICTIONARY price_hist (
    product_id UInt32,
    valid_from Date,
    valid_to   Date,
    price      UInt32
)
PRIMARY KEY product_id
SOURCE(CLICKHOUSE(table 'product_prices' db 'default'))
LAYOUT(RANGE_HASHED())
RANGE(MIN valid_from MAX valid_to)
LIFETIME(MIN 60 MAX 120);
```

Introspect dictionaries:

```sql
SELECT name, status, element_count, last_exception
FROM system.dictionaries;

-- Reload / refresh
SYSTEM RELOAD DICTIONARY city_dim;   -- or SYSTEM RELOAD DICTIONARIES;
```

## 4. Tips & Tricks

- Use `FLAT()` for small, numeric-keyed dictionaries — it is the fastest and simplest.
- Use `dictGetOrDefault` to avoid exceptions on missing keys; use `dictGet` only when a miss is fatal.
- Set `LIFETIME(MIN x MAX y)` to auto-refresh; omit it for static data.
- A `CACHE()` layout is right when the source is remote or enormous and lookups are sparse.
- Dictionaries can be created from files/HTTP without a table, making them good for small static
  reference data.
- `system.dictionaries` is your health dashboard: check `status`, `element_count`, `last_exception`.

## 5. Common Pitfalls (Exam Traps)

- **Trap: choosing `FLAT()` for huge or string-keyed dictionaries.** `FLAT` needs a numeric key and
  fits in memory (roughly ≤ 500k elements); use `HASHED`/`COMPLEX_KEY_HASHED` otherwise.
- **Trap: `dictGet` vs `dictGetOrDefault`.** The former can throw on a missing key; the latter is safe.
- **Trap: the dictionary key type mismatch.** `dictGet('d','attr', key)` requires the key's type to
  match the dictionary's `PRIMARY KEY`; cast with `toUInt32(...)` etc.
- **Trap: assuming dictionaries update instantly.** They refresh per `LIFETIME`; data can be stale.
- **Trap: confusing layout storage.** `CACHE` does not preload everything; `HASHED`/`FLAT` load fully.
- **Trap: forgetting credentials in the source.** A DDL `SOURCE(CLICKHOUSE(...))` that cannot connect
  leaves the dictionary in a failed state (visible in `system.dictionaries`).

## 6. Hands-on Lab

Build the `city_dim` dictionary (section 3) and join the fact table via `dictGet`.

```sql
-- 1. Lookup table + data (as in section 3)
CREATE TABLE cities (
    city_id UInt32, city_name String, region String
) ENGINE = MergeTree ORDER BY city_id;
INSERT INTO cities VALUES (1,'Ha Noi','North'),(2,'Da Nang','Central'),(3,'TP HCM','South');

-- 2. Dictionary over the table source
CREATE DICTIONARY city_dim (
    city_id UInt32, city_name String, region String
)
PRIMARY KEY city_id
SOURCE(CLICKHOUSE(host '<host>' user '<user>' password '<password>'
                  table 'cities' db 'default'))
LAYOUT(FLAT())
LIFETIME(MIN 300 MAX 600);

-- 3. Verify it loaded
SELECT name, status, element_count FROM system.dictionaries WHERE name='city_dim';

-- 4. Use it
SELECT dictGet('city_dim', 'city_name', toUInt32(1)) AS name,
       dictGetOrDefault('city_dim', 'region', toUInt32(99), 'unknown') AS safe_region,
       dictHas('city_dim', toUInt32(2)) AS has_two;
```

## 7. Practice Exam Questions (with answers)

> **Exam-style practice questions — not leaked or official exam content.**

**Q1.** Which layout is fastest for a small, numeric-keyed dictionary?
A) `FLAT()`  B) `CACHE()`  C) `RANGE_HASHED()`  D) `IP_TRIE()`
**Answer: A.** `FLAT` stores values in a directly-indexed array — fastest for small numeric keys.

**Q2.** Which function returns a default value instead of throwing on a missing key?
A) `dictGet`  B) `dictGetOrDefault`  C) `dictHas`  D) `dictGetHierarchy`
**Answer: B.** `dictGetOrDefault` supplies a fallback.

**Q3.** You need attributes valid over a date range. Which layout?
A) `HASHED()`  B) `RANGE_HASHED()`  C) `SPARSE_HASHED()`  D) `CACHE()`
**Answer: B.** `RANGE_HASHED` maps ranges (`RANGE(MIN ... MAX ...)`) to attributes.

**Q4.** A dictionary key is a `String`. `FLAT()` will not work well. Use…
A) `FLAT()`  B) `COMPLEX_KEY_HASHED()`  C) `IP_TRIE()`  D) `RANGE_HASHED()`
**Answer: B.** Non-numeric / composite keys need a complex-key layout.

**Q5.** Where do you check that a dictionary loaded without errors?
A) `system.parts`  B) `system.dictionaries`  C) `system.mutations`  D) `system.merges`
**Answer: B.** `system.dictionaries` shows `status`, `element_count`, `last_exception`.

**Q6.** Which source type lets a dictionary read from another live ClickHouse?
A) `FILE`  B) `HTTP`  C) `CLICKHOUSE`  D) `EXECUTABLE`
**Answer: C.** The `CLICKHOUSE` source reads from a ClickHouse server/table.

**Q7.** What does `LIFETIME(MIN 300 MAX 600)` mean?
A) Keys live 300–600 rows  B) The dictionary refreshes after a random 300–600 second interval
C) Memory 300–600 MB  D) Cache LRU size
**Answer: B.** Refresh cadence is a random interval between MIN and MAX seconds.

## 8. References

- Official docs: *Dictionaries* — `https://clickhouse.com/docs/en/sql-reference/dictionaries`
- Official docs: *dictGet / dictionary functions* — `https://clickhouse.com/docs/en/sql-reference/functions/ext-dict-functions`
- Official docs: *system.dictionaries* — `https://clickhouse.com/docs/en/operations/system-tables/dictionaries`
- Related topics: [01-mutations-and-deletes.md](01-mutations-and-deletes.md), [02-ttl.md](02-ttl.md)
