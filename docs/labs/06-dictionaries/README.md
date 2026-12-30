# Lab 06 — Dictionaries

> Exam domains: Data management | Difficulty: Intermediate | Estimated time: 35 min

## 1. Goal

Build a **dictionary** for fast key → value lookups and use it to enrich analytical queries:

1. create a `MergeTree` lookup table `cities` (`city` → `region`, `country`),
2. create a `DICTIONARY` over it with the **`FLAT`** layout (and see the **`HASHED`** alternative),
3. enrich `orders` with `dictGet` / `dictGetOrDefault`,
4. optionally build a **CSV-sourced** dictionary.

Dictionaries load key→attribute maps fully into memory and answer lookups in **O(1)**, which is much
faster than a `JOIN` for small, slowly-changing dimension tables.

## 2. Prerequisites

- Lab 01 completed (`don_hang_lab` database exists).
- `don_hang.csv` at repo root; `orders` available.

## 3. Environment setup

```bash
cd /Users/mtt/Documents/devops/clickhouse
export HOST=$(grep '^HOST=' .env | cut -d= -f2-)
export PASSWORD=$(grep '^PASSWORD=' .env | cut -d= -f2-)
```

Ensure the source table exists (idempotent, as in Lab 02):

```bash
curl --user "default:${PASSWORD}" \
     --data-binary 'CREATE TABLE IF NOT EXISTS don_hang_lab.orders (order_id UInt32, order_time DateTime, city LowCardinality(String), product LowCardinality(String), quantity UInt8, unit_price UInt32) ENGINE = MergeTree ORDER BY (city, order_time)' \
     "https://${HOST}:8443"

curl --user "default:${PASSWORD}" \
     "https://${HOST}:8443/?query=INSERT%20INTO%20don_hang_lab.orders%20FORMAT%20CSVWithNames" \
     --data-binary @don_hang.csv
```

## 4. Step-by-step instructions

### Step 1 — Create the lookup table

```sql
CREATE TABLE IF NOT EXISTS don_hang_lab.cities
(
    city    String,
    region  String,
    country String
)
ENGINE = MergeTree
ORDER BY city;

INSERT INTO don_hang_lab.cities VALUES
    ('Ha Noi', 'Red River Delta',    'Vietnam'),
    ('Da Nang','South Central Coast','Vietnam'),
    ('TP HCM', 'Southeast',          'Vietnam');
```

### Step 2 — Create the dictionary (`FLAT` layout)

`FLAT` requires a `UInt64` key — good for numeric ids. String keys use `HASHED` / `COMPLEX_KEY_HASHED`.

```sql
CREATE DICTIONARY IF NOT EXISTS don_hang_lab.cities_dict
(
    city    String,
    region  String,
    country String
)
PRIMARY KEY city
SOURCE(CLICKHOUSE(
    HOST '<host>'
    PORT 9440
    USER 'default'
    PASSWORD '<password>'
    SECURE 1
    DB 'don_hang_lab'
    TABLE 'cities'
))
LAYOUT(HASHED())          -- hashed map: String keys, O(1) lookup
LIFETIME(MIN 0 MAX 300);  -- refresh at most every 300s, min 0 = allow immediate
```

> **Layouts cheat-sheet**
>
> | Layout | Key type | Use when |
> | --- | --- | --- |
> | `FLAT()` | `UInt64` | dense small integer keys |
> | `HASHED()` | any single key | string / sparse keys |
> | `COMPLEX_KEY_HASHED()` | composite | multi-column key |
> | `RANGE_HASHED()` | key + date range | time-bounded attributes |
>
> **Cloud note:** the `CLICKHOUSE` source needs explicit credentials + the secure native port (`9440`)
> in ClickHouse Cloud. On a self-managed server you can omit them and use
> `SOURCE(CLICKHOUSE(DB 'don_hang_lab' TABLE 'cities'))`.

### Step 3 — Inspect the loaded dictionary

```sql
-- The dictionary behaves like a read-only table
SELECT * FROM don_hang_lab.cities_dict;

-- Status / memory / last successful load
SELECT name, status, element_count, formatReadableSize(bytes_allocated) AS mem, last_successful_update_time
FROM system.dictionaries
WHERE database = 'don_hang_lab' AND name = 'cities_dict';
```

`status` must be `LOADED` before you query it.

### Step 4 — Enrich queries with `dictGet`

```sql
SELECT
    city,
    dictGet('don_hang_lab.cities_dict', 'region',  city) AS region,
    dictGet('don_hang_lab.cities_dict', 'country', city) AS country,
    sum(quantity * unit_price) AS revenue
FROM don_hang_lab.orders
GROUP BY city, region, country
ORDER BY revenue DESC;
```

Fetch multiple attributes at once (returns a `Tuple`):

```sql
SELECT
    city,
    dictGet('don_hang_lab.cities_dict', ('region', 'country'), city) AS geo
FROM don_hang_lab.orders
GROUP BY city
ORDER BY city;
```

### Step 5 — Safe lookups with `dictGetOrDefault`

```sql
SELECT
    dictGetOrDefault('don_hang_lab.cities_dict', 'region', 'Hai Phong', 'Unknown') AS unknown_region;
```

### Step 6 (optional) — CSV-sourced dictionary

A `FILE`-sourced dictionary reads a local CSV into memory. This works with `clickhouse-local` or a
self-managed server (a Cloud node has no access to your local filesystem).

```bash
# 1. Create a tiny CSV
cat > /tmp/cities.csv <<'CSV'
city,region,country
Ha Noi,Red River Delta,Vietnam
Da Nang,South Central Coast,Vietnam
TP HCM,Southeast,Vietnam
CSV

# 2. Build the dictionary locally (clickhouse-local)
cat > /tmp/cities_dict.sql <<'SQL'
CREATE DICTIONARY cities_file_dict
(
    city    String,
    region  String,
    country String
)
PRIMARY KEY city
SOURCE(FILE(PATH '/tmp/cities.csv' FORMAT 'CSVWithNames'))
LAYOUT(HASHED())
LIFETIME(MIN 0 MAX 300);

SELECT dictGet('cities_file_dict', 'region', 'Da Nang') AS region;
SQL

clickhouse-local --queries-file /tmp/cities_dict.sql
```

## 5. Expected output

```text
-- Step 4
TP HCM   Southeast            Vietnam   74690000
Ha Noi   Red River Delta      Vietnam   72855000
Da Nang  South Central Coast  Vietnam   72595000

-- Step 5
Unknown

-- Step 6 (clickhouse-local)
South Central Coast
```

## 6. Verification

```sql
-- 1. Every order city resolves to a region (no NULLs)
SELECT
    countIf(dictGet('don_hang_lab.cities_dict', 'region', city) = '') AS unresolved
FROM don_hang_lab.orders;   -- 0

-- 2. Dictionary status
SELECT status FROM system.dictionaries
WHERE database='don_hang_lab' AND name='cities_dict';   -- LOADED
```

- `unresolved` = `0`.
- `status` = `LOADED`, `element_count` = `3`.

## 7. Cleanup

```sql
DROP DICTIONARY IF EXISTS don_hang_lab.cities_dict;
DROP TABLE      IF EXISTS don_hang_lab.cities;
```

```bash
rm -f /tmp/cities.csv /tmp/cities_dict.sql
```

## 8. Challenge exercises

1. Add a `is_capital` attribute (`true` only for `Ha Noi`) and expose it via a second `dictGet`.
2. Time the enrichment query against the equivalent `JOIN don_hang_lab.cities` and compare.
3. Create a `RANGE_HASHED()` dictionary mapping `city` to a `region` valid over a date range and
   explain when range-keyed dictionaries are appropriate.

## 9. Solutions

```sql
-- 1. Recreate the table with the extra column, re-load, and reload the dictionary
ALTER TABLE don_hang_lab.cities ADD COLUMN is_capital UInt8 DEFAULT 0;
ALTER TABLE don_hang_lab.cities UPDATE is_capital = 1 WHERE city = 'Ha Noi';
DROP DICTIONARY don_hang_lab.cities_dict;   -- then re-run Step 2 with is_capital added

SELECT city, dictGet('don_hang_lab.cities_dict', 'is_capital', city) AS capital
FROM don_hang_lab.orders GROUP BY city;
```

```sql
-- 2. JOIN equivalent
SELECT o.city, c.region, sum(o.quantity * o.unit_price) AS revenue
FROM don_hang_lab.orders AS o
LEFT JOIN don_hang_lab.cities AS c USING (city)
GROUP BY o.city, c.region;
```

```text
3. RANGE_HASHED(key, start, end) is for attributes that change over time
   (e.g. a city's region history); lookups filter by the query date.
```
