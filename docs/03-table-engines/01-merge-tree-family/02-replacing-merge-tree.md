# ReplacingMergeTree — De-duplication by Sort Key

> Module: 03-table-engines | Difficulty: Intermediate | Exam weight: High

## 1. Concept

`ReplacingMergeTree` keeps **only one row per distinct sort key** once parts merge. It is the
engine you reach for when you have **upserts / updates / CDC** and want the *latest* value of each
entity to win without running an expensive `ALTER ... UPDATE`.

Merge semantics, exactly:

- During a merge, rows that share the **same `ORDER BY` (sort) key value** are reduced to **one**
  row: the one with the **largest `ver`** value (the version column, if provided). If no `ver` is
  given, an arbitrary row among them is kept.
- Merging happens in the **background** and only **within a partition**. So until a merge runs, a
  `SELECT` may still return **multiple rows** for the same key.
- To get correct (de-duplicated) results at query time *before* merge, use **`SELECT ... FINAL`**
  or **`GROUP BY key` + `argMax`**. `OPTIMIZE TABLE ... FINAL` forces a merge immediately.

Variants of the engine:

```sql
ENGINE = ReplacingMergeTree                    -- keep last (arbitrary tie-break)
ENGINE = ReplacingMergeTree(ver)               -- keep row with max ver
ENGINE = ReplacingMergeTree(ver, is_deleted)   -- 'ver' + soft-delete flag column
```

### `is_deleted` (soft delete) — ClickHouse 23.2+

Adding an `is_deleted` column lets you express deletes. During a merge:

- If the surviving row has `is_deleted = 1`, the key is removed from the table **only when the
  table-wide setting `replacing_merge_tree_clean_deleted_rows` is enabled** (and only for parts
  produced by such a merge).
- While that setting is *off* (default), the `is_deleted = 1` row is **kept**, and you must filter
  it out yourself (`WHERE is_deleted = 0` / `... FINAL`).

```sql
CREATE TABLE users
(
    user_id    UInt64,
    name       String,
    ver        DateTime,
    is_deleted UInt8 DEFAULT 0
)
ENGINE = ReplacingMergeTree(ver, is_deleted)
ORDER BY user_id
SETTINGS replacing_merge_tree_clean_deleted_rows = true;
```

## 2. Syntax & Key APIs

```sql
CREATE TABLE t
( ... key ..., ... attrs ..., ver UInt64, is_deleted UInt8 DEFAULT 0 )
ENGINE = ReplacingMergeTree([ver [, is_deleted]])
ORDER BY (key, ...)                 -- THE de-duplication key
[PARTITION BY ...]
```

- `ver` must be numeric, date, or datetime. Larger = newer = wins.
- Without `ver`, ties are resolved arbitrarily — never rely on it for correctness.
- Read-time de-dup tools:
  - `SELECT ... FINAL` — simplest, slower on large tables.
  - `GROUP BY key` with `argMax(attr, ver)` — the performant, explicit idiom.

## 3. Worked Examples

### 3.1 Upsert invoice-style orders

```sql
CREATE TABLE orders_replacing
(
    order_id   UInt32,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32,
    ver        DateTime
)
ENGINE = ReplacingMergeTree(ver)
ORDER BY order_id;

-- Same order_id inserted twice, later version is the correction
INSERT INTO orders_replacing VALUES
  (1, 'Ha Noi', 'Banh mi', 4, 25000, '2026-01-01 08:00:00');
INSERT INTO orders_replacing VALUES
  (1, 'Ha Noi', 'Banh mi', 5, 25000, '2026-01-02 09:00:00');  -- update

-- BEFORE merge: FINAL is required to see the single latest row
SELECT order_id, quantity FROM orders_replacing FINAL
WHERE order_id = 1;                    -- -> quantity = 5

-- Force the merge
OPTIMIZE TABLE orders_replacing FINAL;
```

### 3.2 The `argMax` idiom (FINAL-free)

```sql
SELECT
    order_id,
    argMax(quantity, ver)   AS quantity,
    argMax(city,     ver)   AS city,
    argMax(product,  ver)   AS product
FROM orders_replacing
GROUP BY order_id;
```

### 3.3 Soft delete

```sql
INSERT INTO users VALUES
  (42, 'Alice', '2026-01-01 00:00:00', 0),
  (42, 'Alice', '2026-01-02 00:00:00', 1);   -- deleted

-- With cleanup enabled + FINAL, user 42 disappears:
SELECT * FROM users FINAL WHERE user_id = 42;

-- Without cleanup, filter explicitly:
SELECT * FROM users FINAL WHERE user_id = 42 AND is_deleted = 0;
```

## 4. Tips & Tricks

- **De-dup key = `ORDER BY`.** Not the primary key — the whole sort key tuple.
- Provide a monotonically increasing `ver` (a timestamp or a version number). `ver` is compared
  numerically, so a `UInt64` sequence is cheap; store timestamps at the granularity you need.
- For "current state" queries, `argMax` over a `GROUP BY` scales better than `FINAL`.
- Keep the entity key in its own partition only if you *must* merge frequently; otherwise
  partition by time and accept that de-dup happens when parts of the same partition merge.
- `FINAL` in ClickHouse ≥ 23.9 supports parallel execution; check
  `do_not_merge_across_partitions_select_final` if you need partition-local FINAL.

## 5. Common Pitfalls (Exam Traps)

- **FINAL is not a storage guarantee — it is a query-time operator.** Without `FINAL` (or `argMax`),
  a non-merged table can return duplicate keys.
- **No `ver` → nondeterministic which row survives.** "The latest insert wins" is *not* guaranteed
  unless you pass `ver`.
- **`is_deleted = 1` alone does not remove rows** unless `replacing_merge_tree_clean_deleted_rows`
  is on **and** a merge rewrites the part. Default is off → you still must filter.
- **Cross-partition rows never de-dup.** If the same key lands in two partitions, both survive.
- **`OPTIMIZE FINAL` is a one-off merge**, not a permanent guarantee; later inserts re-introduce
  duplicates until the next merge.
- `argMax` needs a **matching non-key attribute per column** — remember to wrap *every* attribute
  you want, not just one.

## 6. Hands-on Lab

Model order corrections on the `don_hang` dataset.

1. Create `orders_replacing` as in §3.1.
2. Insert `don_hang.csv` rows, then re-insert a handful with a newer `ver` and changed `quantity`.
3. Compare `SELECT count()` with and without `FINAL` — observe duplicates before merge.
4. Run `OPTIMIZE TABLE orders_replacing FINAL` and re-check.
5. Rewrite step 3 using `argMax(...)` and confirm it matches `FINAL`.

```python
import clickhouse_connect, os
from dotenv import load_dotenv
load_dotenv()
c = clickhouse_connect.get_client(host=os.getenv("HOST"),
    user=os.getenv("USER_NAME"), password=os.getenv("PASSWORD"), secure=True)

c.command("""CREATE TABLE IF NOT EXISTS orders_replacing
(order_id UInt32, city LowCardinality(String), product LowCardinality(String),
 quantity UInt8, unit_price UInt32, ver DateTime)
ENGINE = ReplacingMergeTree(ver) ORDER BY order_id""")

c.command("""INSERT INTO orders_replacing
SELECT order_id, city, product, quantity, unit_price, order_time
FROM file('don_hang.csv','CSVWithNames',
 'order_id UInt32, order_time DateTime, city LowCardinality(String),
  product LowCardinality(String), quantity UInt8, unit_price UInt32')""")

# Emulate a correction to order 1
c.command("INSERT INTO orders_replacing VALUES (1,'Ha Noi','Banh mi',9,25000,'2026-03-01 00:00:00')")

print("raw   :", c.query("SELECT count() FROM orders_replacing").result_set[0][0])
print("final :", c.query("SELECT count() FROM orders_replacing FINAL").result_set[0][0])
c.command("OPTIMIZE TABLE orders_replacing FINAL")
print("merged:", c.query("SELECT count() FROM orders_replacing").result_set[0][0])
```

## 7. Practice Exam Questions (with answers)

> **Original, exam-style questions** — not leaked or official content.

**Q1.** Two rows share the same `ORDER BY` key, with `ver` 10 and 20. After a merge, which row
remains?
**A.** The row with `ver = 20`.

**Q2.** A `ReplacingMergeTree` has no version column. Two rows share a key. What is guaranteed after
a merge?
**A.** Exactly one row remains, but **which** one is arbitrary/unspecified.

**Q3.** You insert three corrections for `order_id = 1` and query immediately without `FINAL`. What
can you observe?
**A.** Up to three rows for `order_id = 1` (parts have not merged yet). Use `FINAL` or `argMax`.

**Q4.** Fill in the blank: `ReplacingMergeTree` de-duplicates by the ______ key.
**A.** sorting (`ORDER BY`) key.

**Q5.** With `is_deleted` and the default settings, does a deleted key disappear from `SELECT *`
without `FINAL`?
**A.** No. The `is_deleted = 1` row is retained; cleanup requires
`replacing_merge_tree_clean_deleted_rows = true` plus a merge, and query-time you should filter
`is_deleted = 0` / use `FINAL`.

**Q6.** Same entity key is written to two different partitions. Will it de-dup?
**A.** No — merges (and therefore de-dup) never cross partitions.

**Q7.** Which is generally faster on a large table: `SELECT ... FINAL` or
`GROUP BY key` with `argMax`?
**A.** `GROUP BY ... argMax` (especially historically). `FINAL` improved in 23.9+ but `argMax` is the
portable, explicit idiom.

## 8. References

- ClickHouse docs — ReplacingMergeTree: <https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/replacingmergetree>
- ClickHouse docs — `FINAL` and `do_not_merge_across_partitions_select_final`:
  <https://clickhouse.com/docs/en/sql-reference/statements/select/from>
- Sibling: [03-summing-merge-tree](03-summing-merge-tree.md)
