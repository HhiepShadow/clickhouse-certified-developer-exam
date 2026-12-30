# ClickHouse Certified Developer — Exam Prep Hub

> Your control room for exam preparation. This folder turns the rest of the repository
> (`docs/00-orientation` → `docs/11-advanced-topics`, plus `docs/labs/`) into a focused,
> exam-ready study system.

---

## 1. What's in this folder

| File | Purpose |
| --- | --- |
| [`01-blueprint-and-domains.md`](01-blueprint-and-domains.md) | Domain-by-domain blueprint: what each domain tests, key skills, doc links, estimated weight. |
| [`02-study-plan.md`](02-study-plan.md) | Staged **14-day** plan and **7-day cram** plan with checklists, milestones, and a readiness self-assessment. |
| [`03-cheatsheet.md`](03-cheatsheet.md) | Dense 4-page-style reference: types, engines, functions, JOINs, settings, RBAC. |
| [`practice-questions/README.md`](practice-questions/README.md) | Index + scoring guide for the six practice question banks. |
| [`practice-questions/`](practice-questions/) | **60 original, exam-style questions** across the eight knowledge domains. |

---

## 2. Important disclaimer about the practice questions

> ⚠️ **Every question in `practice-questions/` is an ORIGINAL, exam-style practice question.**
> They are **not** real, leaked, or official exam content — no such material is public or
> permitted. They are calibrated to the same *topics, difficulty, and reasoning style* you
> should expect, and each includes a full answer explanation.

The exam's exact format (question count, duration, passing score, delivery platform, and
whether it is proctored) can change. Always **verify current details on the official
ClickHouse Academy page** before you book. The *knowledge domains* covered here are stable.

---

## 3. How to use the four exam artifacts

Think of exam prep as **three phases**, each leaning on a different artifact:

```text
Phase 1  LEARN      →  docs modules (00-11) + labs        (build understanding)
Phase 2  DRILL      →  practice-questions/ (per domain)   (find weak spots)
Phase 3  SIMULATE   →  timed practice + cheatsheet        (speed + recall)
                     →  02-study-plan.md                  (schedule the phases)
```

### A. `01-blueprint-and-domains.md` — work out *what matters*

Read it **first**. It tells you the eight domains, their relative weight (High / Medium / Low),
and which docs file to read for each. Use it to allocate study time proportionally: spend the
most time on High-weight domains (data modeling, table engines, optimization).

### B. `02-study-plan.md` — turn it into a schedule

Pick the **14-day plan** if you have two weeks, or the **7-day cram plan** if you are short
on time. Each day maps to specific docs files and labs, with checkboxes so you can track
progress. End every run with the **readiness self-assessment**.

### C. `practice-questions/` — measure, don't just read

Drill **one domain file at a time** right after you finish that domain's docs. Answer *before*
revealing the answer, then read the explanation even when you were right (the reasoning is the
point). Track your score per domain; anything below ~80% means re-read that docs module.

### D. `03-cheatsheet.md` — compress for recall

Use it as a **reference while doing practice questions**, then as a **last-minute review** the
night before and the morning of the exam. Don't read it cold the first time — you will not
retain syntax you have never used.

---

## 4. Suggested end-to-end flow

1. Skim [`01-blueprint-and-domains.md`](01-blueprint-and-domains.md) and `docs/README.md` to see the terrain.
2. Follow [`02-study-plan.md`](02-study-plan.md) (14-day or 7-day).
3. After each domain's docs module, do its lab in [`../labs/`](../labs/) and its question bank.
4. On the final day, run the **timed simulation** described in the study plan.
5. Review [`03-cheatsheet.md`](03-cheatsheet.md) and [`../resources/glossary.md`](../resources/glossary.md).

---

## 5. Exam-day quick tips

- **Skim every question first** if the platform allows backtracking; bank the easy marks.
- **Read for "best" not "true"** — many distractors are technically true but not the best answer.
- **Watch for absolute words**: "always", "never", "automatically", "guaranteed". MergeTree
  deduplication, for example, is **not** guaranteed at query time (`FINAL` is required).
- **SQL questions**: check the `ORDER BY`/`PARTITION BY` clause, whether `LowCardinality`/
  `Nullable` is semantically required, and whether the engine can actually merge the rows.
- **Budget time**: if the format is fixed-duration, aim for ~1.2 minutes per question on the
  first pass and return to flagged items.

---

## 6. Related

- [Repo docs index](../README.md)
- [Blueprint & domains](01-blueprint-and-domains.md)
- [Study plan](02-study-plan.md)
- [Cheatsheet](03-cheatsheet.md)
- [Practice questions index](practice-questions/README.md)
- [Glossary](../resources/glossary.md)
