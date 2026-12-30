# Practice Questions — Index & Scoring Guide

> **60 original, exam-style questions** across the eight knowledge domains. These are **not**
> real, leaked, or official exam content — they are written to the same topics, difficulty, and
> reasoning style you should expect. Every question ships with a full answer explanation.

---

## 1. The banks

| Bank | Domain | Questions | Focus |
| --- | --- | --- | --- |
| [`01-data-modeling.md`](01-data-modeling.md) | Data modeling & types | 10 | Types, `Nullable`, `LowCardinality`, schema design |
| [`02-table-engines.md`](02-table-engines.md) | Table engines | 10 | MergeTree-family semantics, engine choice |
| [`03-querying.md`](03-querying.md) | Querying & functions | 10 | Aggregations, JOINs, window functions, arrays |
| [`04-ingestion.md`](04-ingestion.md) | Data ingestion | 10 | `INSERT`, formats, bulk load, Kafka, clients |
| [`05-optimization.md`](05-optimization.md) | Storage & optimization | 10 | Parts/merges, keys, skip indexes, codecs, projections |
| [`06-operations.md`](06-operations.md) | Operations, management & security | 10 | System tables, `query_log`, mutations, TTL, dictionaries, RBAC |

**Total: 60 questions.** Each file ends with a short **answer key summary**.

---

## 2. How to use these banks

1. **Finish the matching docs module first** — questions assume you have read it.
2. **Answer before revealing.** Each question is followed by `**Answer:**` and an explanation.
   Cover the answer, write yours down, then compare.
3. **Question mix**: every bank contains multiple-choice (single best answer) and
   short-answer / SQL-writing questions. For SQL, focus on *correctness* (types, keys,
   semantics), not formatting.
4. **Read the explanation even when correct** — the reasoning is what the exam tests.
5. **Re-drill** any domain where you score below 80%.

---

## 3. Scoring

| Score (per bank of 10) | Verdict |
| --- | --- |
| 9–10 | Strong — move on |
| 7–8 | Solid — note the misses and continue |
| 5–6 | Re-read the docs module, then re-drill |
| ≤ 4 | Re-study the whole domain before proceeding |

Aggregate (60 total): **≥ 48 (80%)** is the target before booking. Below that, use the
[study plan](../02-study-plan.md) readiness self-assessment to find your weakest domain.

### Suggested timing

- Untimed first pass for learning.
- Then a **timed simulation**: 60 questions in ~75 minutes (~1.25 min/question) with no notes.
- Log every wrong answer in a "miss list" and review it the day before the exam.

---

## 4. Related

- [Blueprint & domains](../01-blueprint-and-domains.md)
- [Study plan](../02-study-plan.md)
- [Cheatsheet](../03-cheatsheet.md)
- [Glossary](../../resources/glossary.md)
