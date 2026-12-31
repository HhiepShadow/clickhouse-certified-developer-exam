# Study Plan — 14-Day Plan & 7-Day Cram Plan

> Two staged schedules that map every day to specific docs files and labs. Tick the boxes as
> you go. Both plans end with a **final review day**, a **timed simulation**, and a
> **readiness self-assessment**.

---

## 1. How to use this plan

- **14-day plan** — comfortable pace; assumes ~1.5–2 hours/day and that you do every lab.
- **7-day cram plan** — compressed; assumes ~3–4 hours/day and prioritizes hands-on objectives.
- The `docs/` paths are relative to `docs/` (e.g. `02-data-types` = `docs/02-data-types/`).
- **Rule of thumb**: for each domain, read the docs → do the lab → drill the matching
  practice-question file. Do not skip the drill step; it is what converts reading into recall.

Legend: `[ ]` todo · `[x]` done.

---

## 2. Milestones (both plans)

| Milestone | Checkpoint |
| --- | --- |
| **M1 — Foundations** | Can explain column-oriented storage, parts/granules, and run a `SELECT`. |
| **M2 — Modeling** | Can design a MergeTree schema with correct types, `ORDER BY`, `PARTITION BY`. |
| **M3 — Engines** | Can pick between Replacing/Summing/Aggregating/Collapsing and justify it. |
| **M4 — Querying** | Can write aggregations, joins, window functions, and array SQL correctly. |
| **M5 — Ingestion** | Can bulk-load a file and stand up a Kafka → MV → MergeTree pipeline. |
| **M6 — Optimization** | Can diagnose slow queries via `system.parts`/`query_log` and add an index/codec. |
| **M7 — Ops/Management/Security** | Can read system tables, run/observe a mutation, configure RBAC + TTL. |
| **M8 — Exam ready** | Scoring ≥ 80% per domain on the practice banks *and* passing the timed simulation. |

---

## 3. The 14-day plan

### Week 1 — Foundations & core modeling

**Day 1 — Orientation & environment**
- [ ] Read [`00-orientation/`](../00-orientation/) and [`01-getting-started/`](../01-getting-started/)
- [ ] Confirm client access: `clickhouse-client` or `clickhouse_connect`, run `SELECT version()`
- [ ] Lab: [`labs/`](../labs/) Lab 1 (connect & first query)
- [ ] Milestone: **M1**

**Day 2 — Data types I**
- [ ] Read [`02-data-types/`](../02-data-types/) — numeric, string, date/time
- [ ] Practise `toUInt32`, `toDate`, `toDateTime64`, `CAST`
- [ ] Drill: [`practice-questions/01-data-modeling.md`](practice-questions/01-data-modeling.md) (Q1–Q5)

**Day 3 — Data types II & schema design**
- [ ] Read [`04-schema-design/`](../04-schema-design/) — `ORDER BY`, `PARTITION BY`, keys
- [ ] Practise `Nullable`, `LowCardinality`, `Enum`, `Array`/`Map`
- [ ] Drill: practice bank 01 (Q6–Q10)
- [ ] Milestone: **M2**

**Day 4 — Table engines: MergeTree core**
- [ ] Read [`03-table-engines/01-merge-tree-family/`](../03-table-engines/01-merge-tree-family/)
- [ ] Create a `MergeTree` table from `don_hang.csv`
- [ ] Lab: Lab 2 (load + query)

**Day 5 — Table engines: special MergeTree variants**
- [ ] Study Replacing / Summing / Aggregating / Collapsing (+Versioned)
- [ ] Practise `OPTIMIZE TABLE ... FINAL` to observe engine behaviour
- [ ] Drill: [`practice-questions/02-table-engines.md`](practice-questions/02-table-engines.md)
- [ ] Milestone: **M3**

**Day 6 — Other engines**
- [ ] Read [`03-table-engines/02-log-family/`](../03-table-engines/02-log-family/) & [`03-special-engines/`](../03-table-engines/03-special-engines/)
- [ ] Review [`03-table-engines/04-choosing-an-engine.md`](../03-table-engines/04-choosing-an-engine.md)
- [ ] Skim `Distributed`, `Kafka`, `Memory`, `Null` engines

**Day 7 — Review + buffer**
- [ ] Re-do weak practice questions from banks 01–02
- [ ] Read [`03-cheatsheet.md`](03-cheatsheet.md) sections 1–3
- [ ] Milestone check: **M1–M3 green?**

### Week 2 — Querying, ingestion, optimization, ops

**Day 8 — Aggregations & functions**
- [ ] Read [`05-querying/`](../05-querying/) — `GROUP BY`, `HAVING`, `WITH TOTALS`, aggregates
- [ ] Practise combinators: `countIf`, `sumIf`, `-State`/`-Merge`
- [ ] Drill: [`practice-questions/03-querying.md`](practice-questions/03-querying.md) (Q1–Q5)

**Day 9 — JOINs, windows, arrays**
- [ ] Read JOIN types/algorithms, window functions, array & HOF functions
- [ ] Drill: practice bank 03 (Q6–Q10)
- [ ] Milestone: **M4**

Complete [Cloud labs 01–05](../cloud/README.md) by day 10 and 06–10 by day 13.

**Day 10 — Data ingestion**
- [ ] Read [`06-data-ingestion/`](../06-data-ingestion/)
- [ ] Practise `INSERT ... FORMAT JSONEachRow` and piping a CSV file
- [ ] Lab: ingestion lab; drill [`practice-questions/04-ingestion.md`](practice-questions/04-ingestion.md)
- [ ] Milestone: **M5**

**Day 11 — Storage internals & optimization I**
- [ ] Read [`08-internals-and-optimization/`](../08-internals-and-optimization/) — parts, merges, granules, marks
- [ ] Inspect `system.parts`; run `OPTIMIZE`
- [ ] Drill: [`practice-questions/05-optimization.md`](practice-questions/05-optimization.md) (Q1–Q5)

**Day 12 — Optimization II**
- [ ] Study skip indexes, codecs, projections
- [ ] Drill: practice bank 05 (Q6–Q10)
- [ ] Milestone: **M6**

**Day 13 — Data management, ops, security**
- [ ] Read [`07-data-management/`](../07-data-management/) — mutations, TTL, dictionaries
- [ ] Read [`09-monitoring-and-operations/`](../09-monitoring-and-operations/) — `query_log`, system tables
- [ ] Read [`10-security-access-control/`](../10-security-access-control/) — RBAC, row policies
- [ ] Drill: [`practice-questions/06-operations.md`](practice-questions/06-operations.md)
- [ ] Lab: ops/monitoring lab; Milestone: **M7**

**Day 14 — Final review & timed simulation**
- [ ] Skim [`11-advanced-topics/`](../11-advanced-topics/) at awareness level (replication, sharding, Keeper)
- [ ] Complete [Mock A](mocks/a.md) in 120 minutes using the [mock rules](mocks/README.md).
- [ ] Review [`03-cheatsheet.md`](03-cheatsheet.md) end to end
- [ ] Run the **readiness self-assessment** below
- [ ] Milestone: **M8**

---

## 4. The 7-day cram plan

> Prioritize the [Cloud labs](../cloud/README.md). Complete 01–04 by day 2, 05–06 by day 4 and 07–10 by day 6.

**Day 1 — Foundations + types**
- [ ] Skim [`00-orientation/`](../00-orientation/), [`01-getting-started/`](../01-getting-started/)
- [ ] Read [`02-data-types/`](../02-data-types/) + [`04-schema-design/`](../04-schema-design/)
- [ ] Drill practice bank 01

**Day 2 — Table engines**
- [ ] Read [`03-table-engines/`](../03-table-engines/) (all)
- [ ] Drill practice bank 02

**Day 3 — Querying I**
- [ ] Read [`05-querying/`](../05-querying/) — aggregations, functions
- [ ] Drill practice bank 03 (Q1–Q5)

**Day 4 — Querying II**
- [ ] JOINs, window functions, arrays
- [ ] Drill practice bank 03 (Q6–Q10)

**Day 5 — Ingestion + optimization**
- [ ] Read [`06-data-ingestion/`](../06-data-ingestion/) → drill bank 04
- [ ] Read [`08-internals-and-optimization/`](../08-internals-and-optimization/) → drill bank 05

**Day 6 — Management, ops, security**
- [ ] Read [`07-data-management/`](../07-data-management/), [`09-monitoring-and-operations/`](../09-monitoring-and-operations/), [`10-security-access-control/`](../10-security-access-control/)
- [ ] Drill practice bank 06

**Day 7 — Final review & simulation**
- [ ] Skim [`11-advanced-topics/`](../11-advanced-topics/)
- [ ] Complete [Mock B](mocks/b.md) in 120 minutes after [setup](mocks/README.md).
- [ ] Cheatsheet + glossary review
- [ ] Readiness self-assessment

---

## 5. Readiness self-assessment

Tick only what you can do **without looking anything up**. Aim for **≥ 12 / 16**.

- [ ] 1. Explain parts, partitions, granules, and the primary (sparse) index.
- [ ] 2. Choose correct numeric/date/string types, including when *not* to use `Nullable`.
- [ ] 3. Explain when `LowCardinality` helps and when it hurts.
- [ ] 4. Justify choosing `ReplacingMergeTree` vs `SummingMergeTree` vs `AggregatingMergeTree`.
- [ ] 5. Explain why `ReplacingMergeTree` reads are not automatically deduplicated.
- [ ] 6. Write an aggregation with `HAVING` and a `-State`/`-Merge` pair.
- [ ] 7. Name and distinguish at least four JOIN types and two JOIN algorithms.
- [ ] 8. Write a window function using `PARTITION BY ... ORDER BY`.
- [ ] 9. Explain the difference between `arrayJoin`, `arrayFilter`, and `groupArray`.
- [ ] 10. Bulk-load a CSV/JSONEachRow file correctly and avoid the "too many parts" problem.
- [ ] 11. Describe a Kafka → MaterializedView → MergeTree pipeline.
- [ ] 12. Read a slow query using `system.query_log` and `system.parts` and add a skip index.
- [ ] 13. Explain codecs (`Delta`, `DoubleDelta`, `ZSTD`) and when to apply them.
- [ ] 14. Run an `ALTER ... UPDATE` mutation and confirm it in `system.mutations`.
- [ ] 15. Configure `TTL` to delete old rows and a dictionary with `dictGet`.
- [ ] 16. Create a user/role, `GRANT` privileges, and enforce a row policy.

This checklist measures general knowledge. Judge practical readiness by completing both timed mocks on separate days and correcting mistakes against the [five objectives](01-blueprint-and-domains.md).

---

## 6. Related

- [Blueprint & domains](01-blueprint-and-domains.md)
- [Cheatsheet](03-cheatsheet.md)
- [Practice questions](practice-questions/README.md)
- [Glossary](../resources/glossary.md)
