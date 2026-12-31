# Module 09 — Monitoring & Operations

> Study module for the **ClickHouse Certified Developer** exam.
> Domain: **Operations & monitoring**.

## Overview

A ClickHouse deployment is only as healthy as your ability to **observe** it. This module turns the server's
introspection surfaces — the `system.*` tables, the query log, metrics/events, and log files — into a practical
operations toolkit: what to query, what the numbers mean, and what to do when they go wrong.

Everything here is **SQL-first**: you can diagnose parts, merges, replication lag, memory pressure, and stuck
mutations by querying `system` tables, which is exactly what the exam expects.

Prerequisites: [Module 08 — Internals & Optimization](../08-internals-and-optimization/) (parts, merges, query pipeline).

## Learning objectives

After this module you will be able to:

- Navigate the key **`system.*` tables** and know what each one answers.
- Read **`system.query_log`** to find slow, expensive, and failing queries (`type = 'QueryFinish'` vs `'ExceptionBeforeStart'` or `'ExceptionWhileProcessing'`).
- Distinguish **`system.metrics`**, **`system.events`**, and **`system.asynchronous_metrics`**, and expose them via **`/metrics`** (Prometheus).
- Locate server logs, `system.text_log`, and **`system.crash_log`**.
- Diagnose and fix the common operational failures (too many parts, memory limit, replication lag, stuck mutations, full disk) using concrete queries.

## Topics

| # | File | Focus | Study priority |
| --- | --- | --- | --- |
| 01 | [01-system-tables.md](01-system-tables.md) | Catalogue of important `system.*` tables + useful queries | High |
| 02 | [02-system-query-log.md](02-system-query-log.md) | `query_log` schema, enabling logging, slow/expensive/failed queries | High |
| 03 | [03-metrics-and-logs.md](03-metrics-and-logs.md) | `metrics`/`events`/`asynchronous_metrics`, `/metrics`, logs, crash log | Medium |
| 04 | [04-troubleshooting.md](04-troubleshooting.md) | Playbook: parts, memory, merges, replication, mutations, disk | High |

## Hands-on labs

Labs build a small **ops dashboard** against the lab instance (`don_hang`, `clickhouse_connect`):

1. **Lab 01** — a "health check" query touching `system.parts`, `system.merges`, `system.replicas`.
2. **Lab 02** — find the slowest and most memory-hungry queries in `system.query_log`.
3. **Lab 03** — snapshot `system.metrics`/`system.events` and diff them over time.
4. **Lab 04** — induce a fault (many small parts / memory limit) and follow the troubleshooting playbook.

## Exam checklist

- [ ] I can name the `system` table that answers: parts? merges? running queries? replication state? disks? errors?
- [ ] I know `system.query_log.type` is `Query` / `Exception` (and the meaning of `query_kind`).
- [ ] I can write a query for the **top 5 slowest queries** and the **top 5 by memory**.
- [ ] I can explain the difference between `metrics` (gauges), `events` (counters), and `asynchronous_metrics` (periodic).
- [ ] I know where the Prometheus `/metrics` endpoint is served.
- [ ] I can diagnose `TOO_MANY_PARTS`, `MEMORY_LIMIT_EXCEEDED`, replication lag, stuck mutations, and disk-full with a query each.

---

← [Module 08 — Internals & Optimization](../08-internals-and-optimization/README.md) · [Docs index](../README.md) · End of core modules →
