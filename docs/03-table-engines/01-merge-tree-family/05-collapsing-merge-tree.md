# CollapsingMergeTree — Row Folding with a Sign Column

> For `ccd_lab.orders`, first load the CSV with [Cloud lab 01](../../cloud/README.md). Use the same service for the examples below.

> Module: 03-table-engines | Difficulty: Advanced | Study priority: High

## 1. Concept

`CollapsingMergeTree` supports **updates and deletes** by storing *changes* rather than current
state. Each logical row is represented by a pair of records:

- **`sign = 1`** — the row is "present" (insert / new state).
- **`sign = -1`** — the row is "cancelled" (delete / previous state being replaced).

The `sign` column is `Int8` and is given as the engine argument.

For one sorting key in a merge, equal counts ending in a cancellation leave no rows. Equal counts ending in a state can retain the first cancellation and last state. A valid excess of one state or cancellation leaves that state or cancellation. Larger imbalances indicate bad input.

Compute additive measures over valid event sequences before or after merges.

```sql
SELECT key, sum(measure * sign) AS measure
FROM t
GROUP BY key
HAVING sum(sign) > 0;      -- zero cancels, negative indicates missing state or bad input
```

This idiom works **whether or not** a merge has run. `FINAL` also collapses, but the `sign`-aware
aggregation is the canonical, explicit approach.

## 2. Syntax & Key APIs

```sql
CREATE TABLE t
( key ..., measure ..., sign Int8 )
ENGINE = CollapsingMergeTree(sign)
ORDER BY (key, ...)
[PARTITION BY ...]
```

Rules:

- `sign` must be `Int8` and contain `1` or `-1`.
- Rows are matched for collapsing **within the same sort key and same partition**.
- Write the initial state (+1), then copy the old state with -1, then append the replacement (+1). Keep the sorting key and partition stable. Repeat old measure values on cancellation for signed aggregation.

Read pattern for valid input

```sql
SELECT dims, sum(measure * sign) AS measure
FROM t
GROUP BY dims
HAVING sum(sign) > 0;
```

## 3. Worked Examples

### 3.1 Orders with corrections

```sql
CREATE TABLE orders_collapsing
(
    order_id   UInt32,
    city       LowCardinality(String),
    quantity   Int32,          -- signed so it can be multiplied by sign
    unit_price UInt32,
    sign       Int8
)
ENGINE = CollapsingMergeTree(sign)
ORDER BY order_id;

-- Initial row: order 1 exists
INSERT INTO orders_collapsing VALUES (1, 'Ha Noi', 4, 25000, 1);

-- Correction: cancel old state (-1), then insert new state (+1)
INSERT INTO orders_collapsing VALUES (1, 'Ha Noi', 4, 25000, -1);
INSERT INTO orders_collapsing VALUES (1, 'Ha Noi', 5, 25000,  1);

-- Delete order 1 entirely
INSERT INTO orders_collapsing VALUES (1, 'Ha Noi', 5, 25000, -1);
```

Read current state (works before *and* after merges):

```sql
SELECT order_id, sum(quantity * sign) AS quantity
FROM orders_collapsing
GROUP BY order_id
HAVING sum(sign) > 0;      -- order 1 is gone => empty result
```

Force a merge and compare raw storage:

```sql
SELECT count() FROM orders_collapsing;         -- raw rows (may include +/- pairs)
OPTIMIZE TABLE orders_collapsing FINAL;
SELECT count() FROM orders_collapsing;         -- collapsed: pairs removed
```

### 3.2 Why you must collapse before aggregating

```sql
-- WRONG: double-counts cancellations and can be inflated by -1 rows
SELECT city, sum(quantity) FROM orders_collapsing GROUP BY city;

-- RIGHT: weight by sign and filter deleted keys
SELECT city, sum(quantity * sign) AS quantity
FROM orders_collapsing
GROUP BY city
HAVING sum(sign) > 0;
```

## 4. Tips & Tricks

- Multiply **every additive measure by `sign`** and always end with `HAVING sum(sign) > 0`.
- Use *signed* measure types (`Int32`, `Int64`, `Float64`) so `measure * sign` is well-typed.
- Remember the ordering rule: to replace a row, insert the `-1` (old) row **before** the `+1` (new)
  row for the same key.
- Use this engine for frequent updates when the producer knows the previous state. Keep `sign` out of the sorting key so opposite signs can match.

## 5. Common Pitfalls (Exam Traps)

- **Collapsing is not guaranteed before a merge.** A raw `SELECT` may show both `+1` and `-1` rows.
- **Failing to multiply by `sign`** inflates or corrupts aggregates — the #1 exam trap.
- **Forgetting `HAVING sum(sign) > 0`** keeps logically deleted keys in the result.
- An out-of-order cancellation can leave both signs after a merge.
- **Unequal sign counts across partitions** prevent collapsing (merges are per-partition).
- Unlike `ReplacingMergeTree`, there is **no version column** — the engine cannot order competing
  `+1` rows; use `VersionedCollapsingMergeTree` when you need deterministic ordering.

## 6. Hands-on Lab

Simulate order edits and deletions on the `don_hang` data.

1. Create `orders_collapsing` as in §3.1.
2. Insert the `don_hang.csv` rows with `sign = 1` and `quantity` cast to `Int32`.
3. Insert a correction (a `-1` then a `+1` with a changed quantity) for one order.
4. Insert a `-1` for another order to delete it.
5. Show that `GROUP BY ... sum(quantity*sign) HAVING sum(sign) > 0` matches the intended state.
6. Run `OPTIMIZE ... FINAL` and show the raw row count drops while the *corrected* query is stable.

```python
import clickhouse_connect, os
from dotenv import load_dotenv
load_dotenv()
c = clickhouse_connect.get_client(host=os.getenv("HOST"),
    user=os.getenv("USER_NAME"), password=os.getenv("PASSWORD"), secure=True)

c.command("""CREATE TABLE IF NOT EXISTS orders_collapsing
(order_id UInt32, city LowCardinality(String), quantity Int32,
 unit_price UInt32, sign Int8)
ENGINE = CollapsingMergeTree(sign) ORDER BY order_id""")

c.command("""INSERT INTO orders_collapsing
SELECT order_id, city, toInt32(quantity), unit_price, 1
FROM ccd_lab.orders""")

# Correct order 1: cancel then re-add
c.command("INSERT INTO orders_collapsing VALUES (1,'Ha Noi',4,25000,-1)")
c.command("INSERT INTO orders_collapsing VALUES (1,'Ha Noi',9,25000, 1)")

print(c.query("""SELECT order_id, sum(quantity*sign) q
FROM orders_collapsing GROUP BY order_id HAVING sum(sign)>0
ORDER BY order_id LIMIT 5""").result_set)
```

## 7. Practice Exam Questions (with answers)

> **Original, exam-style questions** — not leaked or official content.

**Q1.** Which sign value marks a row as cancelled?
**A.** `-1`.

**Q2.** What is the type of the sign column?
**A.** `Int8`.

**Q3.** Why must measures be multiplied by `sign` when reading?
**A.** Because the stored rows are *state changes*, not current values; `sum(measure * sign)` cancels
the `-1` rows against their `+1` counterparts.

**Q4.** What does `HAVING sum(sign) > 0` accomplish?
**A.** It drops keys whose net sign is zero or negative — i.e. logically deleted rows.

**Q5.** Two matching rows arrive in order -1 then +1. Will a merge of just that pair leave zero rows?

**A.** No. Equal counts ending with a state retain both rows. The normal cancellation sequence +1 then -1 collapses.

**Q6.** A `+1` row for key K is in January and the matching `-1` is in February. Will they collapse?
**A.** No — merges never cross partitions, so they stay separate. The sign-aware query still yields
the correct net result.

**Q7.** How can a producer cancel a specific state even when its events arrive out of order?

**A.** Use `VersionedCollapsingMergeTree(sign, version)` with a matching version on the cancellation. For latest-version wins without cancellation records, use `ReplacingMergeTree(version)`.

## 8. References

- ClickHouse docs — CollapsingMergeTree: <https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/collapsingmergetree>
- ClickHouse docs — SIGN and the collapsing algorithm:
  <https://clickhouse.com/docs/en/engines/table-engines/mergetree-family/collapsingmergetree#collapsing-algorithm>
- Sibling: [06-versioned-collapsing-merge-tree](06-versioned-collapsing-merge-tree.md)
