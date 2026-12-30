# Practice Bank 03 — Querying & Functions

> 10 **original, exam-style** questions (not real exam content). Topics: aggregations, JOINs,
> window functions, arrays & higher-order functions, subqueries.
> Cover the answer, attempt it, then compare.

---

### Q1. What does `arrayJoin` do to the result set?

A. Filters rows where the array is empty
B. Produces one output row per array element (expands rows)
C. Collapses an array into a single value
D. Sorts the array

**Answer:** **B.** `arrayJoin` is a row-multiplying function: for each input row, it emits one
row per element of the array (scalar values are duplicated). It is not a filter — to remove rows
use `WHERE`/`arrayFilter`. This row expansion is often combined with `GROUP BY` to "unnest" tags.

---

### Q2. Which expression returns the number of users who had at least one error?

A. `count(user_id)`
B. `count(DISTINCT user_id)` / `uniq(user_id)`
C. `countIf(status = 'error')`
D. `sum(user_id)`

**Answer:** **B.** `count(DISTINCT user_id)` (or `uniq(user_id)`) counts distinct users. Option C
counts *error events*, not users. `uniq` gives an approximate but fast distinct count;
`uniqExact` is exact but slower.

---

### Q3. Which JOIN type returns only left-side rows that have **no** matching right-side row?

A. `LEFT JOIN`
B. `ANTI JOIN` (`LEFT ANTI JOIN`)
C. `SEMI JOIN`
D. `FULL JOIN`

**Answer:** **B. `LEFT ANTI JOIN`.** `SEMI JOIN` returns left rows that *do* have a match (but
only left columns); `ANTI JOIN` returns the complement — left rows with no match. `LEFT JOIN`
keeps all left rows regardless of matches.

---

### Q4. (Short answer) Write a query that returns, per `city`, the running total of `quantity`
ordered by `order_time`, using a window function.

**Answer:**

```sql
SELECT
    city,
    order_time,
    quantity,
    sum(quantity) OVER (
        PARTITION BY city
        ORDER BY order_time
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS running_total
FROM orders
ORDER BY city, order_time;
```

The `OVER (PARTITION BY city ORDER BY order_time)` restarts the sum per city and accumulates it
in time order. `ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW` makes the frame a cumulative
sum. Without the frame clause, the default frame for an ordered window is already
`RANGE UNBOUNDED PRECEDING ... CURRENT ROW` for aggregates, but being explicit is safer.

---

### Q5. What is the difference between `WITH TOTALS` and `WITH ROLLUP`?

A. They are identical
B. `WITH TOTALS` adds a single grand-total row; `WITH ROLLUP` produces hierarchical subtotals
C. `WITH ROLLUP` removes NULL groups
D. `WITH TOTALS` sorts the output

**Answer:** **B.** `WITH TOTALS` appends one extra row with the aggregate over the whole result
(useful for a grand total). `WITH ROLLUP` generates subtotal rows at each level of the
`GROUP BY` hierarchy (like SQL `ROLLUP`). `WITH CUBE` goes further, producing subtotals for all
column combinations.

---

### Q6. (Short answer) Explain the practical difference between `hash` and `partial_merge`
JOIN algorithms, and when you would switch.

**Answer:** The `hash` algorithm (the default) builds an in-memory hash table from the
right-hand table, giving fast lookups — but it requires the right table to **fit in memory**.
If it does not, the query fails or spills poorly. `partial_merge` (and `full_sorting_merge`)
sort both sides and merge them, using far less memory at the cost of being slower — the right
choice for **large-to-large** joins. `grace_hash` also spills to disk for big joins. Use
`GLOBAL JOIN` with `Distributed` to avoid re-sending the right table to each shard.

---

### Q7. Given `tags Array(String)`, which expression returns the rows whose tags contain
`'vip'`?

A. `WHERE arrayJoin(tags) = 'vip'`
B. `WHERE has(tags, 'vip')`
C. `WHERE tags = 'vip'`
D. `WHERE 'vip' IN tags` returns a String

**Answer:** **B. `WHERE has(tags, 'vip')`.** `has` tests array membership and keeps the row
intact. Option A also filters, but `arrayJoin` **expands rows** first, so it would duplicate
matching rows (and change the result cardinality). `arrayContains` is an alias of `has`.

---

### Q8. Which function collects all values of a group into an array?

A. `arrayJoin`
B. `groupArray`
C. `arrayMap`
D. `splitByChar`

**Answer:** **B. `groupArray`.** Within a `GROUP BY`, `groupArray(x)` aggregates values into an
array per group. `groupUniqArray(x)` collects distinct values. `arrayMap` applies a lambda to
array elements; `arrayJoin` expands arrays into rows; `splitByChar` splits a string.

---

### Q9. (Short answer) What does this return, and why does the result depend on `-OrNull`?

```sql
SELECT sumOrNull(x) FROM t WHERE 1 = 0;
```

**Answer:** It returns **`NULL`** (once the empty group is treated). Without the `-OrNull`
combinator, `sum` over an empty set returns `0` (the neutral element). `sumOrNull` returns `NULL`
when there are no rows, which distinguishes "sum is genuinely zero" from "no data".
Similarly, `-OrDefault` returns the type's default value instead.

---

### Q10. (Short answer) A query groups rows and you need the value of `url` for the row with the
maximum `views` in each group. Which aggregate is the cleanest, and why not `max(url)`?

**Answer:** Use `argMax(url, views)` (or `argMin` for the minimum). `argMax(value, comparator)`
returns `value` at the row where `comparator` is maximal. `max(url)` would return the
**lexicographically greatest string**, not the URL of the highest-views row — a classic trap.
Alternative: `topK` or a window function (`FIRST_VALUE ... ORDER BY views DESC`).

---

## Answer key summary

| Q | Answer |
| --- | --- |
| 1 | B — `arrayJoin` expands rows |
| 2 | B — `count(DISTINCT …)` / `uniq` |
| 3 | B — `LEFT ANTI JOIN` |
| 4 | Window `sum() OVER (PARTITION BY city ORDER BY order_time …)` |
| 5 | B — grand total vs hierarchical subtotals |
| 6 | `hash` (in-memory) vs `partial_merge` (low-memory, large joins) |
| 7 | B — `has(tags, 'vip')` |
| 8 | B — `groupArray` |
| 9 | `NULL`; `-OrNull` signals empty aggregation |
| 10 | `argMax(url, views)` beats `max(url)` |

---

[← Table engines](02-table-engines.md) · [Next: Ingestion →](04-ingestion.md)
