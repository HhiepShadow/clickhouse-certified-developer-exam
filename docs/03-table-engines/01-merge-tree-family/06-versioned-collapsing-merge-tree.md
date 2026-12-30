# VersionedCollapsingMergeTree — Deterministic Row Folding

> Module: 03-table-engines | Difficulty: Advanced | Exam weight: Medium

## 1. Concept

`VersionedCollapsingMergeTree` is the "ordered" variant of `CollapsingMergeTree`. It adds a
**`version`** column next to the `sign` column so that rows which must be folded together can be
**ordered deterministically**, even when they arrive in different parts or out of order.

Merge semantics: within the same **`ORDER BY` key**, rows are first sorted by **`version`
(descending)**, and then pairs of `sign = +1` and `sign = -1` are folded. The `version` is part of
the engine argument list:

```sql
ENGINE = VersionedCollapsingMergeTree(sign, version)
```

Why it matters: plain `CollapsingMergeTree` cannot always guarantee that a `+1` arriving later
"beats" the `-1` for the same key, because the engine has no ordering column — it relies on
insertion/merge order. Adding `version` makes the collapse deterministic regardless of insertion
order.

Like `CollapsingMergeTree`, correct reads still require the **sign-aware aggregation**:

```sql
SELECT key, sum(measure * sign) AS measure
FROM t
GROUP BY key
HAVING sum(sign) > 0;
```

## 2. Syntax & Key APIs

```sql
CREATE TABLE t
( key ..., measure ..., sign Int8, version UInt64 )
ENGINE = VersionedCollapsingMergeTree(sign, version)
ORDER BY (key, ...)         -- NOT the version; version is a separate ordering column
[PARTITION BY ...]
```

Rules:

- `sign` is `Int8` (`1` / `-1`); `version` is any numeric/date type.
- `version` determines the order in which candidate rows are considered for folding — **higher is
  newer**.
- Do **not** place `version` in `ORDER BY`; it is handled by the engine.
- Read idiom is identical to `CollapsingMergeTree`: `sum(measure * sign)` +
  `HAVING sum(sign) > 0`.
- `FINAL` also collapses deterministically here.

## 3. Worked Examples

### 3.1 Insert-order-independent collapse

```sql
CREATE TABLE orders_vc
(
    order_id   UInt32,
    city       LowCardinality(String),
    quantity   Int32,
    unit_price UInt32,
    sign       Int8,
    version    UInt64
)
ENGINE = VersionedCollapsingMergeTree(sign, version)
ORDER BY order_id;
```

Insert the same correction **out of order** — the engine still collapses correctly because of
`version`:

```sql
-- new state arrives FIRST
INSERT INTO orders_vc VALUES (1, 'Ha Noi', 5, 25000,  1, 2);
-- old state arrives LATER
INSERT INTO orders_vc VALUES (1, 'Ha Noi', 4, 25000, -1, 1);
```

Read current state:

```sql
SELECT order_id, sum(quantity * sign) AS quantity
FROM orders_vc
GROUP BY order_id
HAVING sum(sign) > 0;                      -- -> quantity = 5

-- After a merge / FINAL the pair is folded at the storage level:
OPTIMIZE TABLE orders_vc FINAL;
SELECT * FROM orders_vc FINAL;
```

### 3.2 Full CRUD sequence with versions

```sql
-- create (v1)
INSERT INTO orders_vc VALUES (2,'Da Nang', 3, 35000,  1, 1);
-- update (cancel v1, create v2)
INSERT INTO orders_vc VALUES (2,'Da Nang', 3, 35000, -1, 1);
INSERT INTO orders_vc VALUES (2,'Da Nang', 7, 35000,  1, 2);
-- delete (cancel v2)
INSERT INTO orders_vc VALUES (2,'Da Nang', 7, 35000, -1, 2);

SELECT order_id, sum(quantity*sign) FROM orders_vc
GROUP BY order_id HAVING sum(sign) > 0;    -- order 2 is gone
```

## 4. Tips & Tricks

- Use a **monotonically increasing `version`** (a sequence number or event timestamp) to make the
  collapse well-defined.
- `VersionedCollapsingMergeTree` = `CollapsingMergeTree` + ordering safety; prefer it whenever
  inserts can be reordered (retries, multiple writers, Kafka partitions).
- Keep the same **partition** for all versions of a key so folding can occur.
- Use **signed** measure types so `measure * sign` is well-typed.
- Combine `sum(measure * sign)` with `HAVING sum(sign) > 0` in **every** analytical query.

## 5. Common Pitfalls (Exam Traps)

- **Forgetting `sum(... * sign)` / `HAVING sum(sign) > 0`** — same trap as `CollapsingMergeTree`.
- **Putting `version` into `ORDER BY`** — it must be the engine's second argument, not part of the
  sort key. This changes de-dup/collapse behaviour.
- **Assuming collapse happened without FINAL/merge.** Raw reads still show `+1`/`-1` pairs.
- **Cross-partition rows never fold** — keep a key's versions in one partition.
- Confusing this engine with `ReplacingMergeTree`: VersionedCollapsing stores **change records**
  (both states) and folds pairs; Replacing keeps **one** row per key.

## 6. Hands-on Lab

Do a deterministic update/delete simulation on the `don_hang` data.

1. Create `orders_vc` as in §3.1.
2. Insert `don_hang.csv` rows with `sign = 1` and `version = 1`.
3. For one order, insert the **new state first** (`+1`, version 2), then the **old state** (`-1`,
   version 1) — reversed order — and confirm the sign-aware query still yields the new value.
4. For another order, append a `-1` with the same version to delete it.
5. Run `OPTIMIZE ... FINAL` and show the raw count drops while the query stays stable.

```python
import clickhouse_connect, os
from dotenv import load_dotenv
load_dotenv()
c = clickhouse_connect.get_client(host=os.getenv("HOST"),
    user=os.getenv("USER_NAME"), password=os.getenv("PASSWORD"), secure=True)

c.command("""CREATE TABLE IF NOT EXISTS orders_vc
(order_id UInt32, city LowCardinality(String), quantity Int32,
 unit_price UInt32, sign Int8, version UInt64)
ENGINE = VersionedCollapsingMergeTree(sign, version) ORDER BY order_id""")

c.command("""INSERT INTO orders_vc
SELECT order_id, city, toInt32(quantity), unit_price, 1, 1
FROM file('don_hang.csv','CSVWithNames',
 'order_id UInt32, order_time DateTime, city LowCardinality(String),
  product LowCardinality(String), quantity UInt8, unit_price UInt32')""")

# Out-of-order correction for order 1 (new first, old later)
c.command("INSERT INTO orders_vc VALUES (1,'Ha Noi',9,25000, 1, 2)")
c.command("INSERT INTO orders_vc VALUES (1,'Ha Noi',4,25000,-1, 1)")

print(c.query("""SELECT order_id, sum(quantity*sign) q
FROM orders_vc GROUP BY order_id HAVING sum(sign)>0 ORDER BY order_id LIMIT 3""").result_set)
```

## 7. Practice Exam Questions (with answers)

> **Original, exam-style questions** — not leaked or official content.

**Q1.** What is the engine argument list for `VersionedCollapsingMergeTree`?
**A.** `(sign, version)`.

**Q2.** What is the role of `version`?
**A.** It orders candidate rows deterministically so folding is well-defined even if inserts arrive
out of order.

**Q3.** Should `version` be part of `ORDER BY`?
**A.** No — it is a separate engine argument, not part of the sort key.

**Q4.** Given rows with `(sign=-1, version=1)` and `(sign=+1, version=2)` for the same key, which
represents the current state?
**A.** The `+1` row (version 2 is newer); the pair folds and the surviving value is the version-2
row's.

**Q5.** How do you read the current state reliably before a merge?
**A.** `SELECT key, sum(measure*sign) FROM t GROUP BY key HAVING sum(sign) > 0`.

**Q6.** What is the key difference from plain `CollapsingMergeTree`?
**A.** `CollapsingMergeTree` has only `sign` and relies on insertion/merge order; the versioned
variant adds `version` for deterministic ordering.

**Q7.** Two versions of one key end up in different partitions. Will they collapse?
**A.** No — folding never crosses partitions.

## 8. References

- ClickHouse docs — VersionedCollapsingMergeTree: <https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/versionedcollapsingmergetree>
- Sibling: [05-collapsing-merge-tree](05-collapsing-merge-tree.md)
