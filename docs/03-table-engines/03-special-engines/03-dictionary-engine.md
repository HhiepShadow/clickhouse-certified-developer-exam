# Dictionary Engine

> Module: 03-table-engines | Difficulty: Intermediate | Study priority: Medium

## 1. Concept

A **dictionary** in ClickHouse is an in-memory key→value structure, optimised for very fast lookups
used by joins and enrichment. The **`Dictionary` table engine** exposes a dictionary **as a table**,
so you can `SELECT` from it or use `dictGet`, and the planner can special-case joins where the
right-hand side is a dictionary.

Flow:

```
external source (file / HTTP / MySQL / ...)
        │  loaded periodically or on demand
        ▼
   DICTIONARY (in-memory key → attributes)
        │
        ├── dictGet('db.dict', 'attr', key)          ← scalar lookup
        └── CREATE TABLE ... ENGINE = Dictionary(...) ← query it like a table
```

Key facts:

- Dictionaries are **keyed**. The key can be a simple type (e.g. `UInt64`) or a **compound key**
  (a tuple).
- They **cache data in RAM** and refresh on a schedule or on demand — they are not a storage engine
  for facts.
- The `Dictionary` engine is ideal for **star-schema dimension** enrichment: join a big fact stream
  to small dimension dictionaries instead of to large tables.

## 2. Syntax & Key APIs

Define the dictionary (`CREATE DICTIONARY`), then expose it as a table:

```sql
CREATE DICTIONARY city_dict
(
    city String,          -- key
    tz   String,          -- attribute
    code String           -- attribute
)
PRIMARY KEY city
SOURCE(FILE(path '/var/lib/clickhouse/user_files/cities.csv' format 'CSVWithNames'))
LAYOUT(HASHED())
LIFETIME(MIN 300 MAX 600);

-- Expose it as a table
CREATE TABLE city_dict_table
( city String, tz String, code String )
ENGINE = Dictionary(city_dict);
```

Query patterns:

```sql
-- As a table
SELECT * FROM city_dict_table WHERE city = 'Ha Noi';

-- Scalar lookup anywhere in a query
SELECT dictGet('city_dict', 'tz', city) AS tz FROM orders LIMIT 3;

-- Compound key + multiple attributes at once
SELECT dictGet('city_dict', ('tz','code'), city) FROM orders LIMIT 1;
```

Inspect dictionaries:

```sql
SELECT name, status, key_names, attribute_names, last_successful_update_time
FROM system.dictionaries;
```

Main `SOURCE` types: `FILE`, `HTTP`, `EXECUTABLE`, `CLICKHOUSE`, `MYSQL`, `POSTGRESQL`, `MONGODB`, ...
Main `LAYOUT` types: `FLAT`, `HASHED`, `SPARSE_HASHED`, `COMPLEX_KEY_HASHED`, `RANGE_HASHED`,
`CACHE`, `DIRECT`, ...
`LIFETIME` controls the refresh interval (`MIN`/`MAX` seconds).

## 3. Worked Examples

### 3.1 A city → timezone dictionary from a file

```sql
-- cities.csv:  city,tz,code
-- Ha Noi,Asia/Bangkok,HAN
CREATE DICTIONARY city_dict
( city String, tz String, code String )
PRIMARY KEY city
SOURCE(FILE(path 'cities.csv' format 'CSVWithNames'))
LAYOUT(HASHED())
LIFETIME(MIN 60 MAX 120);

CREATE TABLE city_dict_table (city String, tz String, code String)
ENGINE = Dictionary(city_dict);
```

### 3.2 Enrich orders without a JOIN

```sql
SELECT
    city,
    dictGet('city_dict', 'tz', city) AS tz,
    count() AS orders
FROM orders
GROUP BY city
ORDER BY orders DESC;
```

### 3.3 Dictionary join vs table join

```sql
-- Dictionary lookup (fast, cached in RAM)
SELECT o.order_id, dictGet('city_dict', 'tz', o.city) AS tz
FROM orders o LIMIT 5;

-- Equivalent join against a small MergeTree dimension table
SELECT o.order_id, d.tz
FROM orders o
LEFT JOIN city_dim d ON o.city = d.city
LIMIT 5;
```

## 4. Tips & Tricks

- Use dictionaries for **small, slowly-changing dimensions**. Facts stay in MergeTree tables.
- Prefer `dictGet` in `SELECT`/`WHERE` over joining the whole dimension table — it avoids a join
  and uses the in-memory cache.
- Pick the right `LAYOUT`: `HASHED` for larger dictionaries, `FLAT` for small numeric-key ones,
  `COMPLEX_KEY_HASHED` for tuple keys, `RANGE_HASHED` for range (SCD) keys.
- Set a sensible `LIFETIME`; a very short lifetime hammers the source, a very long one stales.
- The `Dictionary` engine table can be joined directly; the planner knows it is a dictionary.

## 5. Common Pitfalls (Exam Traps)

- **Dictionaries are not durable storage.** They are rebuilt/refreshed from the source; they are not
  a place to write your facts.
- **A missing key returns the attribute's default** (`0`/empty), not `NULL` — unless you use the
  `dictGetOrDefault`/`dictGetOrNull` variants.
- **Key type must match.** `PRIMARY KEY city` (String) queried with a numeric key type won't work.
- **`LAYOUT` matters.** A `COMPLEX_KEY_*` layout is required for tuple keys; `FLAT` only supports
  small numeric keys.
- **`Dictionary` engine ≠ `dictGet` only.** You can also `SELECT` from the engine table; both are
  valid.
- **Not the same as `Set` or `Join` engines** — dictionaries are defined globally with refresh and
  layouts; `Set`/`Join` engines are simple in-memory structures for specific query patterns.

## 6. Hands-on Lab

1. Create `cities.csv` with city, tz, code (one row per city in `don_hang.csv`).
2. Create `city_dict` (FILE source, `HASHED`, `LIFETIME` 60/120) and the `city_dict_table`.
3. Enrich an `orders` aggregation with `dictGet(...,'tz',city)`.
4. Verify with `SELECT ... FROM system.dictionaries`.
5. Compare the plan of a dictionary lookup vs a join to a small MergeTree dimension table.

```python
import clickhouse_connect, os
from dotenv import load_dotenv
load_dotenv()
c = clickhouse_connect.get_client(host=os.getenv("HOST"),
    user=os.getenv("USER_NAME"), password=os.getenv("PASSWORD"), secure=True)

c.command("""CREATE DICTIONARY IF NOT EXISTS city_dict
(city String, tz String, code String)
PRIMARY KEY city
SOURCE(FILE(path 'cities.csv' format 'CSVWithNames'))
LAYOUT(HASHED()) LIFETIME(MIN 60 MAX 120)""")

print(c.query("SELECT name, status FROM system.dictionaries").result_set)
```

## 7. Practice Exam Questions (with answers)

> **Original, exam-style questions** — not leaked or official content.

**Q1.** Where is a dictionary's data kept, and how is it refreshed?
**A.** In memory (RAM), refreshed from its `SOURCE` according to `LIFETIME` (or on demand).

**Q2.** Which engine exposes a dictionary as a queryable table?
**A.** `ENGINE = Dictionary(dict_name)`.

**Q3.** What does `dictGet('city_dict', 'tz', 'Ha Noi')` return, and what if the key is missing?
**A.** The `tz` attribute for `'Ha Noi'`; for a missing key it returns the attribute type's default
value (use `dictGetOrDefault`/`dictGetOrNull` to control this).

**Q4.** Which `LAYOUT` would you pick for a dictionary with a `(id UInt64, date Date)` compound key?
**A.** A compound-key layout, e.g. `COMPLEX_KEY_HASHED` (or `RANGE_HASHED` if range lookups are
needed).

**Q5.** Are dictionaries a good place to store fact tables you insert into?
**A.** No — they are read-mostly, refreshed from a source; facts belong in MergeTree tables.

**Q6.** What does `LIFETIME(MIN 60 MAX 120)` do?
**A.** The dictionary refreshes at a random interval between 60 and 120 seconds, staggering reloads.

**Q7.** Name two advantages of `dictGet` over a JOIN to a small dimension table.
**A.** (1) No join step / lower overhead; (2) the attributes are cached in RAM for fast lookups.

## 8. References

- ClickHouse docs — Dictionary: <https://clickhouse.com/docs/en/sql-reference/dictionaries>
- ClickHouse docs — Dictionary table engine: <https://clickhouse.com/docs/en/engines/table-engines/special/dictionary>
- ClickHouse docs — `dictGet` functions: <https://clickhouse.com/docs/en/sql-reference/functions/ext-dict-functions>
- Next: [04-file-and-null](04-file-and-null.md)
