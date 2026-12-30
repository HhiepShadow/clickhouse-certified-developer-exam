# Module 05 — Querying

Querying is the other **high-weight domain** of the ClickHouse Certified Developer exam. This module covers the
full analytical SQL surface — `SELECT`, aggregations, joins, window functions, arrays/maps/tuples, higher-order
functions, date/time functions, CTEs/subqueries — and closes with **query optimization**, which ties everything
back to the storage design in [Module 04](../04-schema-design/README.md).

> Audience: engineers preparing for the ClickHouse Certified Developer exam.
> All labs target the repo's ClickHouse Cloud environment and the [`don_hang.csv`](../../don_hang.csv) dataset.

## Overview

ClickHouse SQL is **ANSI-SQL-like but with important extensions**: column transformers, `LIMIT BY`, `FINAL`,
`PREWHERE`, aggregate combinators, `WITH ROLLUP/CUBE/TOTALS`, `GROUP BY ALL`, and a rich functional library for
arrays, higher-order functions and time series. Knowing *which* ClickHouse-specific constructs exist — and
*when* they beat a plain rewrite — is exactly what the querying domain tests.

## Learning objectives

By the end of this module you will be able to:

- Write correct `SELECT`/`WHERE`/`GROUP BY`/`ORDER BY`/`LIMIT` queries and explain `PREWHERE`, `FINAL`, `DISTINCT`.
- Use the aggregation toolkit (`uniq` family, `quantile`, `groupArray`, `-If`/`-State`/`-Merge` combinators).
- Choose the right join type and algorithm, and read `ASOF JOIN` for time-series data.
- Write window functions with `OVER`, frames, `row_number`/`rank`/`lag`/`lead` and running totals.
- Manipulate arrays and maps with `arrayJoin`, `ARRAY JOIN`, `arrayMap`/`arrayFilter`/`arrayReduce`.
- Use lambdas and higher-order functions (`arrayFold`, tuples with lambdas).
- Use date/time functions (`toStartOf*`, `toYYYYMM`, `formatDateTime`, `dateDiff`, `date_trunc`).
- Structure queries with CTEs and subqueries.
- Read query plans (`EXPLAIN`), reason about primary-key pruning, `PREWHERE`, and tune settings.

## Topics

| # | Topic | Focus |
| --- | --- | --- |
| 01 | [SELECT Fundamentals](01-select-fundamentals.md) | Clauses, `PREWHERE`, `FINAL`, `DISTINCT`, column transformers, `FORMAT` |
| 02 | [Aggregations](02-aggregations.md) | `GROUP BY`, combinators, `uniq`/`quantile`, `groupArray`, rollup |
| 03 | [Joins](03-joins.md) | Join types/algorithms, `ASOF`, `GLOBAL JOIN`, `subquery + IN` |
| 04 | [Window Functions](04-window-functions.md) | `OVER`, frames, ranking, running totals, named windows |
| 05 | [Array / Map / Tuple Functions](05-array-map-tuple-functions.md) | `arrayJoin`, `ARRAY JOIN`, `arrayMap`, Map & tuple access |
| 06 | [Higher-Order Functions](06-higher-order-functions.md) | Lambdas, `arrayMap`/`arrayFold`, tuples + lambdas |
| 07 | [Date & Time Functions](07-date-time-functions.md) | `toStartOf*`, `formatDateTime`, `dateDiff`, time zones |
| 08 | [CTEs & Subqueries](08-cte-and-subqueries.md) | `WITH`, scalar/`IN`/`EXISTS` subqueries |
| 09 | [Query Optimization](09-query-optimization.md) | `EXPLAIN`, pruning, `PREWHERE`, settings |

## Hands-on labs

Each topic ends with a runnable lab. Suggested flow on `don_hang`:

1. Filter and shape result sets; compare `WHERE` vs `PREWHERE` (topic 01).
2. Compute revenue, unique orders, and quantiles; try rollup (topic 02).
3. Join orders to a small `products` dimension; try an `ASOF JOIN` on a price-history table (topic 03).
4. Rank products per city with window functions and compute a running total (topic 04).
5. Explode `groupArray` results with `arrayJoin`; filter with `arrayFilter` (topics 05–06).
6. Bucket orders by hour/day/month with date functions (topic 07).
7. Verify pruning with `EXPLAIN indexes = 1` and tune `max_threads` (topic 09).

## Exam checklist

- [ ] I can explain what `PREWHERE` does and when ClickHouse applies it automatically.
- [ ] I know the difference between `uniq` (approx) and `uniqExact`, and when to use each.
- [ ] I can use `-If`, `-State`, `-Merge`, `-OrNull`, `-OrDefault` combinators.
- [ ] I can write `GROUP BY ALL`, `WITH ROLLUP/CUBE/TOTALS`, and `HAVING`.
- [ ] I can pick a join type and an `ASOF JOIN` for time-series.
- [ ] I can write a window function with a frame and a running total.
- [ ] I can use `arrayJoin`, `ARRAY JOIN`, `arrayMap`/`arrayFilter`/`arrayReduce`.
- [ ] I can write and read lambdas in higher-order functions.
- [ ] I can use `toStartOf*`, `toYYYYMM`, `formatDateTime`, `dateDiff`, `date_trunc`.
- [ ] I can read `EXPLAIN` output and reason about primary-key / `PREWHERE` pruning.
