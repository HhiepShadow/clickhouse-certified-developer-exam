# Quotas & Settings Profiles

> Module: 10-security-access-control | Difficulty: intermediate | Study priority: **medium within the security domain**.

## 1. Concept

Two different guardrails are easy to confuse:

- **Quota** (`CREATE QUOTA`) — a *time-window resource limiter*. It tracks how much work a principal has done
  in an interval and rejects further work when a threshold is exceeded (e.g. "max 1000 queries per hour", "max
  100 million result rows per day", "max 10 failed queries per hour").
- **Settings profile** (`CREATE SETTINGS PROFILE`) — a *named bundle of query settings* assigned to users/roles,
  including hard ceilings (`max_memory_usage`), behavioural flags (`readonly`), and validated invariants
  (`CONSTRAINT`). It controls *how* a query may run, not *how much* over time.

A quota limits **quantity over time**; a settings profile limits **per-query behaviour**. `CONSTRAINT` inside a
settings profile enforces a `CHECK` on setting values (or a `READONLY` lock on a setting), which is a third
distinct idea.

## 2. Syntax & Key APIs

```sql
-- Quota: limits per time interval
CREATE QUOTA [IF NOT EXISTS] name
  [KEYED BY {user_name | ip_address | client_key | ...}]
  [FOR INTERVAL n {SECOND|MINUTE|HOUR|DAY|WEEK|MONTH} [MAX ...]]
  [TO {user | role | ALL | ALL EXCEPT ...}, ...]

-- Settings profile: named set of settings
CREATE SETTINGS PROFILE [IF NOT EXISTS] name
  [SETTINGS setting = value, ...]
  [CONSTRAINT constraint_name CHECK setting <= value | READONLY]
  [TO {user | role | ALL | ALL EXCEPT ...}, ...]

ALTER QUOTA name RENAME TO new_name;
ALTER SETTINGS PROFILE name TO user1, user2;
DROP QUOTA [IF EXISTS] name;
DROP SETTINGS PROFILE [IF EXISTS] name;

SHOW QUOTAS;
SHOW SETTINGS PROFILES;
SHOW CREATE QUOTA name;
SHOW CREATE SETTINGS PROFILE name;
```

Quota limit keywords you should know: `MAX QUERIES`, `MAX QUERY RESULT ROWS`, `MAX ERRORS`, `MAX RESULT ROWS`,
`MAX EXECUTION TIME`, `MAX READ BYTES`, `MAX RESULT BYTES`, `MAX NETWORK BYTES`, etc. `KEYED BY` decides the
counting dimension (per user, per IP, ...).

Common settings inside a profile:

| Setting | Meaning |
| --- | --- |
| `max_memory_usage` | Per-query memory ceiling (bytes). |
| `max_execution_time` | Query timeout (seconds). |
| `max_threads` | Parallelism. |
| `readonly` | `0` allow all, `1` = read-only except settings, `2` = fully read-only. |
| `max_result_rows` / `result_overflow_mode` | Cap result size, and what to do (`throw`/`break`). |
| `join_algorithm`, `max_bytes_before_external_group_by` | Memory-friendly behaviour. |

## 3. Worked Examples

**Query and error quota per user, hourly:**

```sql
CREATE QUOTA analyst_quota
  KEYED BY user_name
  FOR INTERVAL 1 HOUR MAX QUERIES 1000, MAX ERRORS 50, MAX RESULT ROWS 50000000
  TO role_analyst;
```

`role_analyst` members may run at most 1000 queries/hour and at most 50 failing queries/hour, with a 50M-row
result cap. Exceeding a limit returns a quota-exceeded error.

**Read-mostly settings profile with a memory cap:**

```sql
CREATE SETTINGS PROFILE profile_bi
  SETTINGS max_memory_usage = 8000000000,      -- 8 GB
           max_execution_time = 60,
           readonly = 1                          -- can change settings but not write data
  TO role_bi;
```

**Hard constraint (validated invariant):**

```sql
CREATE SETTINGS PROFILE profile_strict
  SETTINGS max_threads = 4
  CONSTRAINT cap_threads CHECK max_threads <= 8
  TO role_bi;
```

The `CHECK` prevents a user (or a profile overlay) from ever setting `max_threads` above 8; a violating value is
rejected.

**Lock a setting as read-only inside the profile:**

```sql
CREATE SETTINGS PROFILE profile_locked
  SETTINGS max_memory_usage = 2000000000
  CONSTRAINT mem_readonly READONLY
  TO alice;
```

Now `alice` cannot change `max_memory_usage` at query time.

## 4. Tips & Tricks

- Apply profiles/quotas to **roles** (not individual users) for maintainability; add per-user overrides only
  when necessary.
- `TO ALL EXCEPT role_admin` gives everyone a baseline profile while sparing admins.
- Watch which profile is effective: profiles stack by *specificity* (user > role > default); if two profiles set
  the same setting, the closest/most specific wins.
- Long values support `KiB`/`MiB`/`GiB`-style literals in some contexts, but docs often use raw bytes —
  prefer explicit numbers in exams unless the literal is shown.
- `readonly = 0` allows everything; `readonly = 1` blocks DDL/DML but permits `SET`; `readonly = 2` blocks `SET`
  too. Know the difference.

## 5. Common Pitfalls (Exam Traps)

- **Quota vs settings profile confusion.** A quota does **not** cap a single query's memory; that's
  `max_memory_usage` in a settings profile. Conversely a settings profile does **not** throttle query *rate*.
- **`CONSTRAINT ... CHECK` is not a quota.** It validates one setting's value; it does not count usage over time.
- **Forgetting the `FOR INTERVAL`.** A quota without an interval/threshold does nothing.
- **Assuming quota units are per-query.** Quota counters accumulate **per interval**, per key.
- **`readonly=2` surprises.** It also blocks `SET` of settings, which can break tools that adjust settings.
- **Cloud specifics.** ClickHouse Cloud manages some cluster-level resource settings; user-level quotas/profiles
  still work via SQL.

## 6. Hands-on Lab

Build on the analyst roles from [topic 01](01-users-and-roles.md):

```sql
-- 1) A quota limiting a role to 100 queries/hour and 20 errors/hour
CREATE QUOTA lab_quota
  KEYED BY user_name
  FOR INTERVAL 1 HOUR MAX QUERIES 100, MAX ERRORS 20
  TO role_analyst;

-- 2) A settings profile capping memory and making queries read-only,
--    with a validated constraint on threads
CREATE SETTINGS PROFILE lab_profile
  SETTINGS max_memory_usage = 4000000000, max_execution_time = 30, readonly = 1
  CONSTRAINT max_threads_cap CHECK max_threads <= 8
  TO role_analyst;

-- 3) Inspect
SHOW QUOTAS;
SHOW SETTINGS PROFILES;
SHOW CREATE SETTINGS PROFILE lab_profile;
```

Verify as an `role_analyst` user:

```sql
-- Should be allowed (read-only select)
SELECT city, sum(quantity) FROM shop.orders GROUP BY city;

-- Should fail: profile is read-only (readonly=1 blocks writes)
INSERT INTO shop.orders VALUES (1, now(), 'Ha Noi', 'Banh mi', 1, 25000);  -- ACCESS_DENIED

-- Should fail the constraint
SET max_threads = 16;  -- CONSTRAINT max_threads_cap violated
```

You should see a read-only denial for the `INSERT` and a constraint violation for the oversized `SET`.

## 7. Practice Exam Questions (with answers)

> Exam-style, original questions (not leaked exam content).

**Q1.** Which object limits how many queries a user may run per hour?
- A) `SETTINGS PROFILE`
- B) `QUOTA`
- C) `ROW POLICY`
- D) `COLUMN MASK`

**Answer: B.** Quotas enforce per-interval usage limits.

**Q2.** Which setting caps a single query's memory usage?
**Answer:** `max_memory_usage` (typically set via a settings profile).

**Q3.** What does `CONSTRAINT x CHECK max_threads <= 8` in a settings profile do?

**Answer:** It validates that the effective value of `max_threads` never exceeds 8; a value violating the check
is rejected. It is a per-setting invariant, not a time-based counter.

**Q4.** What is the difference between a settings profile and a quota in one sentence?
**Answer:** A settings profile controls *how a query may run* (per-query behaviour/settings); a quota controls
*how much work* a principal may do over a time interval.

**Q5.** `readonly = 1` versus `readonly = 2`?
**Answer:** `1` blocks DDL/DML but still allows changing settings; `2` is fully read-only and also blocks `SET`.

**Q6.** In `CREATE QUOTA q KEYED BY user_name FOR INTERVAL 1 HOUR MAX QUERIES 10`, what is counted and how often?
**Answer:** It counts *queries per user_name*, reset every 1-hour interval; the 11th query in the window fails.

**Q7.** Which command shows the DDL of a settings profile?
**Answer:** `SHOW CREATE SETTINGS PROFILE <name>` (list with `SHOW SETTINGS PROFILES`).

## 8. References

- ClickHouse docs — *Quotas* (`CREATE QUOTA`), *Settings profiles* (`CREATE SETTINGS PROFILE`), *Settings constraints*.
- Previous topic: [`02-row-and-column-policies.md`](02-row-and-column-policies.md)
- Module index: [`README.md`](README.md)
- Related: session/query settings — [`../08-internals-and-optimization`](../08-internals-and-optimization/)
