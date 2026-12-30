# Module 10 — Security & Access Control

> Difficalty: intermediate | Exam weight: **medium** (users/roles/RBAC are commonly tested; row/column policies and quotas are awareness-to-applied).

## Overview

ClickHouse ships a complete, **SQL-driven** access control system: users, roles, privileges, quotas, settings
profiles, row policies, column masks, and more are all ordinary DDL objects managed with `CREATE / ALTER / DROP`
statements. This module covers how to authenticate users, grant fine-grained privileges, restrict what data a
user can *see* (row policies) and *read* (column masks), and how to bound resource usage (quotas and settings
profiles).

Two configuration worlds coexist and this is a favourite exam trap:

- **SQL-driven access control** — objects live in `access_control_path` (a local directory) and are managed with
  DDL: `CREATE USER`, `CREATE ROLE`, `GRANT`, `CREATE QUOTA`, ... This is the modern, recommended way.
- **XML-driven access control** — `users.xml` / `config.xml` sections (`<users>`, `<profiles>`, `<quotas>`).
  Still supported, mostly for the `default` user and for bootstrapping. It cannot be inspected with DDL and
  cannot be mixed for the same entity.

## Learning objectives

By the end of this module you can:

- Create and alter users and roles with SQL, and grant/revoke privileges at the right granularity.
- Understand authentication methods (password, `sha256_password`, `ssh`, `ldap`) and the `IDENTIFIED` clause.
- Restrict a user to specific hosts with `HOST` clauses.
- Design a least-privilege RBAC model and apply it with roles.
- Create `ROW POLICY` filters and `COLUMN MASK` expressions, and attach them to users/roles.
- Create `QUOTA` objects and `SETTINGS PROFILE` objects (including read-only profiles and `CONSTRAINT`).
- Know what ClickHouse Cloud manages on your behalf versus what you control.

## Topics

- [`01-users-and-roles.md`](01-users-and-roles.md) — SQL RBAC: `CREATE USER/ROLE`, `GRANT/REVOKE`, authentication, hosts.
- [`02-row-and-column-policies.md`](02-row-and-column-policies.md) — `CREATE ROW POLICY`, `CREATE COLUMN MASK`.
- [`03-quotas-and-settings-profiles.md`](03-quotas-and-settings-profiles.md) — `CREATE QUOTA`, `CREATE SETTINGS PROFILE`, `CONSTRAINT`.

## Hands-on labs

Each topic file contains a self-contained lab. Suggested flow against the `don_hang` dataset:

1. Create an analyst role and user; grant read-only on the orders table.
2. Add a row policy so an APAC analyst only sees their cities, plus a column mask on `unit_price`.
3. Attach a quota (query/error limits) and a settings profile (memory cap, read-only) to the user.

## Exam checklist

- [ ] I can write `CREATE USER` / `CREATE ROLE` / `GRANT` / `REVOKE` from memory.
- [ ] I know the difference between **SQL users** (`access_control_path`) and **XML users** (`users.xml`).
- [ ] I can name all four privileges plus `GRANT OPTION` and explain `partial revokes`.
- [ ] I can create a `ROW POLICY` and a `COLUMN MASK` and attach them to a role.
- [ ] I can create a `QUOTA` for queries/errors/result rows and a read-only `SETTINGS PROFILE`.
- [ ] I know how `CONSTRAINT` on a settings profile differs from a quota.
- [ ] I understand what ClickHouse Cloud pre-configures and what remains under my control.

## Cross-references

- Privilege targets (databases/tables/columns): [`../03-table-engines`](../03-table-engines/)
- System tables for auditing: [`../09-monitoring-and-operations`](../09-monitoring-and-operations/)
- Practice questions index: [`../exam/practice-questions/`](../exam/practice-questions/)
