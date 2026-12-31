# Row Policies & Column Masks

> Module: 10-security-access-control | Difficulty: intermediate | Study priority: **medium within the security domain**.

## 1. Concept

`GRANT SELECT` answers *"may this principal read the table?"*. **Row policies** and **column masks** answer the
finer questions:

- **Row policy** (`CREATE ROW POLICY`) — a *filter predicate* that is transparently ANDed onto every `SELECT`
  (and `DELETE`/`UPDATE`-style read) for selected users/roles. The user never sees rows that fail the predicate.
- **Column mask** (`CREATE COLUMN MASK`) — a *transformation function* applied to a column on read, so a user
  sees a masked value (e.g. `null`, `0`, or a hash) instead of the real one.

Both are ClickHouse *access-control entities* stored alongside users/roles and applied automatically at query
time. If multiple policies match a principal and the table has no explicit condition, ClickHouse combines them;
`AS PERMISSIVE` (default) ORs predicates together while `AS RESTRICTIVE` ANDs them.

This is different from **quotas** (resource limits) and from **projections/materialized columns** (performance,
not security).

## 2. Syntax & Key APIs

```sql
-- Row policy: users/roles see only matching rows
-- Grammar (abridged): CREATE ROW POLICY [IF NOT EXISTS] name
--   ON [db.]table
--   [FOR SELECT | FOR INSERT]              -- operation the policy applies to
--   [AS {PERMISSIVE | RESTRICTIVE}]
--   [USING condition]
--   TO {user | role | ALL | ALL EXCEPT ...}, ...

CREATE ROW POLICY apac_only
  ON shop.orders
  AS RESTRICTIVE
  USING city IN ('Ha Noi', 'Da Nang', 'TP HCM')
  TO role_analyst;

-- A permissive alternative scoped to one user
CREATE ROW POLICY dn_only
  ON shop.orders
  FOR SELECT
  USING city = 'Da Nang'
  TO alice;

-- Column mask: mask unit_price for a role, show NULL instead
CREATE COLUMN MASK hide_price
  ON shop.orders
  USING 0
  TO role_analyst;

-- Mask only for a specific column and return a constant/hash
CREATE COLUMN MASK mask_city
  ON shop.orders
  USING if(city = 'Ha Noi', 'redacted', city)
  TO alice;

-- Apply to several principals at once
ALTER ROW POLICY apac_only ON shop.orders TO role_analyst, role_manager;

-- Inspect / drop
SHOW ROW POLICIES;              -- list all row policies
SHOW CREATE ROW POLICY apac_only ON shop.orders;
SHOW COLUMN MASKS;
DROP ROW POLICY apac_only ON shop.orders;
DROP COLUMN MASK hide_price ON shop.orders;
```

How policies combine (this is frequently tested):

| Clause | Effect when several policies apply |
| --- | --- |
| `AS PERMISSIVE` (default) | Policies are **OR-ed**: a row is visible if **any** permissive policy allows it. |
| `AS RESTRICTIVE` | Policies are **AND-ed**: a row is visible only if **all** restrictive policies allow it. |
| both present | Restrictive predicates are AND-ed with the OR of permissive predicates. |

If a table has *only* restrictive policies, ClickHouse adds an implicit `DENY ALL` permissive base, so rows must
satisfy every restrictive condition.

## 3. Worked Examples

**Regional data isolation.** Two analysts, two regions, one table:

```sql
CREATE ROLE role_hn;
CREATE ROLE role_dn;

CREATE ROW POLICY p_hn ON shop.orders AS RESTRICTIVE USING city = 'Ha Noi' TO role_hn;
CREATE ROW POLICY p_dn ON shop.orders AS RESTRICTIVE USING city = 'Da Nang' TO role_dn;

GRANT SELECT ON shop.orders TO role_hn;
GRANT SELECT ON shop.orders TO role_dn;
```

`role_hn` users now see only Ha Noi rows even though they hold an unrestricted `SELECT`.

**Masking PII-ish price column.**

```sql
CREATE COLUMN MASK mask_price ON shop.orders USING 0 TO role_hn;

-- role_hn now reads:
--   SELECT order_id, unit_price FROM shop.orders;
--   unit_price -> 0 for every row
```

**Combining row + column restriction** gives cell-level control: rows filtered by policy, sensitive columns
neutralised by mask.

## 4. Tips & Tricks

- `TO ALL` applies a policy to every user/role; `TO ALL EXCEPT role_admin` covers everyone but admins — handy
  for a global "deny by default" baseline.
- Prefer `AS RESTRICTIVE` when you want a *hard* guardrail that cannot be widened by another permissive grant.
- A column mask uses the **same function context as the SELECT**, so you can reference other columns:
  `USING if(quantity > 100, 0, unit_price)`.
- Row policies apply to `SELECT`; for `DELETE`/lightweight operations the `FOR` clause matters — check which
  operation you are protecting.
- These entities live in `access_control_path`, so back up/`SHOW CREATE` them like other RBAC objects.

## 5. Common Pitfalls (Exam Traps)

- **Confusing permissive and restrictive semantics.** The default `PERMISSIVE` **widens** access (OR); it does
  not restrict. Use `RESTRICTIVE` to deny-by-default.
- **Expecting masks to hide the column.** A mask returns a *value*, not a schema change — the column still exists
  with masked content. To hide entirely, revoke the column (`REVOKE SELECT(unit_price)`) instead.
- **Assuming policies replace `GRANT`.** You still need `SELECT`; the policy only narrows rows/values.
- **`TO user` vs `TO role`.** A policy attached to a role only affects users who have the role *active*.
- **Thinking a row policy is a quota.** A quota limits *how many* queries/rows; a policy limits *which* rows.

## 6. Hands-on Lab

Using `shop.orders` from the [previous lab](01-users-and-roles.md):

```sql
-- 1) Regional isolation for two analyst roles
CREATE ROLE role_hn;
CREATE ROLE role_dn;
GRANT SELECT ON shop.orders TO role_hn, role_dn;

CREATE ROW POLICY p_hn ON shop.orders AS RESTRICTIVE USING city = 'Ha Noi' TO role_hn;
CREATE ROW POLICY p_dn ON shop.orders AS RESTRICTIVE USING city = 'Da Nang' TO role_dn;

-- 2) Mask the price for role_hn
CREATE COLUMN MASK mask_price ON shop.orders USING 0 TO role_hn;

-- 3) Assign and verify
CREATE USER hanoi_analyst IDENTIFIED WITH sha256_password BY '<pwd>' DEFAULT ROLE role_hn;
SHOW ROW POLICIES;
SHOW COLUMN MASKS;
```

Log in as `hanoi_analyst`:

```sql
SELECT city, unit_price FROM shop.orders;   -- only 'Ha Noi', unit_price = 0
SELECT count() FROM shop.orders;            -- counts Ha Noi orders only
```

Expected: `city` is always `Ha Noi` and `unit_price` is always `0` — proving both mechanisms are active.

## 7. Practice Exam Questions (with answers)

> Exam-style, original questions (not leaked exam content).

**Q1.** Which statement restricts a role to rows where `city = 'Da Nang'`?
- A) `CREATE ROW POLICY p ON shop.orders USING city = 'Da Nang' TO role_dn;`
- B) `CREATE POLICY p ON shop.orders WHERE city = 'Da Nang';`
- C) `GRANT SELECT WHERE city = 'Da Nang' ON shop.orders TO role_dn;`
- D) `CREATE FILTER city ON shop.orders = 'Da Nang';`

**Answer: A.** `CREATE ROW POLICY ... USING <predicate> TO <principal>` is the correct form.

**Q2.** A table has two permissive row policies for the same role, one allowing `city='Ha Noi'` and one allowing
`city='Da Nang'`. What rows become visible?
**Answer:** The **union** — both Ha Noi and Da Nang rows (permissive = OR).

**Q3.** What does `AS RESTRICTIVE` change about policy combination?
**Answer:** Restrictive policies are AND-ed: a row is visible only if every restrictive policy on the principal
allows it. With only restrictive policies, an implicit DENY-ALL base applies.

**Q4.** You created a `COLUMN MASK ... USING 0` on `unit_price`. What does the user see?
- A) The column is removed from the schema
- B) The real price
- C) `0` for every row
- D) An error on SELECT

**Answer: C.** The mask returns the expression value (`0`); the column still exists.

**Q5.** Do row policies grant read access to a table?
**Answer:** No — they only *narrow* rows. The principal still needs `SELECT` (directly or via a role).

**Q6.** Which command lists row policies?
**Answer:** `SHOW ROW POLICIES` (and `SHOW CREATE ROW POLICY <name> ON <table>` for one).

**Q7.** How do you apply a baseline deny for everyone except an `admin` role?
**Answer:** Create a restrictive policy `TO ALL EXCEPT role_admin`.

## 8. References

- ClickHouse docs — *Row policies*, *Column masks* (`CREATE ROW POLICY`, `CREATE COLUMN MASK`).
- Previous topic: [`01-users-and-roles.md`](01-users-and-roles.md)
- Next topic: [`03-quotas-and-settings-profiles.md`](03-quotas-and-settings-profiles.md)
