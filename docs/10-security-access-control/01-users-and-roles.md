# Users, Roles & SQL-Driven RBAC

> Module: 10-security-access-control | Difficulty: intermediate | Study priority: **high within the security domain**.

## 1. Concept

ClickHouse access control is built on four entity types:

| Entity | Purpose | Example |
| --- | --- | --- |
| **User** | An identity that connects to the server. | `CREATE USER analyst` |
| **Role** | A named bundle of privileges assigned to users. | `CREATE ROLE readonly` |
| **Privilege** | A permission on an object (or globally). | `SELECT ON db.*` |
| **Quota / Settings profile / Row policy / Column mask** | Constraints attached to users/roles. | `CREATE QUOTA ...` |

Privileges are granted to users or roles with `GRANT` and removed with `REVOKE`. A user's *effective* privileges
are the union of directly-granted privileges plus those inherited through granted roles.

Two storage models:

- **SQL users** — created with DDL, stored under `access_control_path` (default `/var/lib/clickhouse/access/`),
  each entity serialized as `.sql`. This is the recommended model and works identically in Cloud.
- **XML users** — defined in `users.xml`. The built-in `default` user is typically XML-defined (with `no_password`
  or `access_management=1` in a lab). XML entities are read-only from the SQL side.

> You cannot have the same name defined in both `users.xml` and SQL. Turning on SQL users means ClickHouse keeps
> the `default` XML user only if `users.xml` still declares it.

## 2. Syntax & Key APIs

```sql
-- Create a role and a user
CREATE ROLE analyst;
CREATE USER alice IDENTIFIED WITH sha256_password BY '<strong-password>';

-- Authenticate variations (no real secrets here)
CREATE USER svc  IDENTIFIED WITH plaintext_password BY '<pwd>';       -- stored as plaintext hash
CREATE USER safe IDENTIFIED WITH sha256_password   BY '<pwd>';        -- recommended
CREATE USER ro   IDENTIFIED WITH no_password;                         -- e.g. local-only
ALTER  USER safe IDENTIFIED WITH ssh_key;                             -- SSH public-key auth (self-managed)
ALTER  USER ldap_user IDENTIFIED WITH ldap SERVER 'ldap_server_name';

-- Restrict which hosts may connect
CREATE USER intern IDENTIFIED WITH no_password HOST IP '10.0.0.0/8';
CREATE USER local  IDENTIFIED WITH no_password HOST LOCAL;
ALTER  USER local  HOST NAME 'client1.example.com', NAME 'client2.example.com';

-- Grant privileges to a role (privilege ON <db>.<table>)
GRANT SELECT ON shop.orders TO analyst;
GRANT SELECT ON shop.*      TO analyst;

-- Grant the role to users
GRANT analyst TO alice;

-- Direct grants to a user are also allowed
GRANT INSERT ON shop.orders TO writer;

-- Revoke
REVOKE SELECT ON shop.orders FROM analyst;
REVOKE analyst FROM alice;

-- Inspect
SHOW GRANTS FOR alice;
SHOW CREATE USER alice;      -- shows auth method, hosts, default roles, settings
SHOW CREATE ROLE analyst;
SELECT * FROM system.users;         -- users known to the server
SELECT * FROM system.roles;         -- roles
SELECT * FROM system.grants;        -- every grant
SELECT * FROM system.current_roles; -- roles active in the current session
```

Privilege taxonomy (memorize these):

| Privilege | Applies to | Meaning |
| --- | --- | --- |
| `SELECT` | db/table/column | Read rows/columns |
| `INSERT` | db/table/column | Write rows |
| `ALTER` | db/table | Structural & mutation changes (`ALTER TABLE`), incl. some `UPDATE/DELETE` |
| `CREATE` | db/table/dictionary/view | Create / attach objects |

Plus administrative privileges: `CREATE USER`, `ALTER USER`, `DROP USER`, `CREATE ROLE`, `ROLE ADMIN`,
`SETTINGS PROFILES`, `SHOW ACCESS`, `SYSTEM`, and `ACCESS MANAGEMENT` (grants all access-management rights).

`GRANT OPTION` lets a grantee re-grant the same privilege:

```sql
GRANT SELECT ON shop.* TO analyst WITH GRANT OPTION;
```

## 3. Worked Examples

**Least-privilege analyst model.** Create a role that can only read the orders table, then attach a user:

```sql
CREATE ROLE role_analyst;
GRANT SELECT ON shop.orders TO role_analyst;

CREATE USER alice
  IDENTIFIED WITH sha256_password BY '<pwd>'
  HOST IP '203.0.113.0/24'
  DEFAULT ROLE role_analyst;
```

`DEFAULT ROLE` auto-activates the role on login (otherwise the user must `SET ROLE role_analyst`).

**Column-scoped grant.** Only allow reading two columns:

```sql
GRANT SELECT(city, product) ON shop.orders TO role_analyst;
```

**Separation of duties.** A writer role that can insert but not mutate schema:

```sql
CREATE ROLE role_writer;
GRANT INSERT ON shop.orders TO role_writer;
GRANT role_writer TO bob;

-- Bob must explicitly activate the role unless DEFAULT ROLE is set
-- SET ROLE role_writer;
```

**Why roles, not direct grants?** Roles are reusable, auditable, and revocable in one place. Prefer granting to
roles and assigning roles to users; only use direct grants for one-off exceptions.

## 4. Tips & Tricks

- Use `SET DEFAULT ROLE <role> TO <user>` (or `DEFAULT ROLE` in `CREATE USER`) so analysts don't have to type
  `SET ROLE` every session.
- `SHOW GRANTS FOR <user>` prints the *effective* inherited privileges — quickest audit command.
- `system.grants` is queryable and joinable with `system.roles` / `system.users` for reporting.
- On a lab/cluster without ZooKeeper, `access_control_path` is local per server; in replicated setups, replicate
  the `access/` directory or use ZooKeeper-backed RBAC.
- ClickHouse Cloud pre-creates a `default` admin user and manages console access; you can still `CREATE USER`
  / `CREATE ROLE` for application connections via the SQL interface.

## 5. Common Pitfalls (Exam Traps)

- **XML vs SQL:** editing `users.xml` and expecting `SHOW CREATE USER` to reflect it — it won't. XML entities
  are invisible to DDL inspection.
- **Forgetting `DEFAULT ROLE`** — a granted role is *not* active until the user runs `SET ROLE` or has it as a
  default role.
- **`plaintext_password`** stores a hash but is meant for testing; `sha256_password` is the production choice.
- **Host restriction mismatch:** a user with `HOST IP '10.0.0.0/8'` cannot connect from the public internet even
  with correct credentials — a very common "why can't I log in" trap.
- **`ALTER` assumes `CREATE`/`DROP`.** In ClickHouse, `ALTER TABLE ... ADD COLUMN` needs `ALTER`; but
  `CREATE TABLE` needs `CREATE`, and `DROP TABLE` needs `DROP`. (ClickHouse historically folded several into the
  grant set — read the exact privilege required for the statement.)
- **Granting on `*.*`** grants system-wide; the exam often wants a scoped grant instead.

## 6. Hands-on Lab

Goal: build an analyst persona against the `don_hang` dataset.

```sql
-- 0) Load the data as an admin (engine shown in module 03)
CREATE TABLE shop.orders
(
    order_id   UInt32,
    order_time DateTime,
    city       LowCardinality(String),
    product    LowCardinality(String),
    quantity   UInt8,
    unit_price UInt32
)
ENGINE = MergeTree
ORDER BY (city, order_time);

-- 1) Create role + user
CREATE ROLE role_analyst;
GRANT SELECT ON shop.orders TO role_analyst;

CREATE USER alice
  IDENTIFIED WITH sha256_password BY '<pwd>'
  HOST IP '203.0.113.0/24'
  DEFAULT ROLE role_analyst;

-- 2) Verify
SHOW GRANTS FOR alice;
SELECT user_name, role_name FROM system.current_roles;
```

Connect as `alice` with `clickhouse_connect` (see `lab_clickhouse_connect.py`) and run:

```sql
SELECT city, sum(quantity * unit_price) AS revenue
FROM shop.orders
GROUP BY city ORDER BY revenue DESC;
```

Then confirm `INSERT` is denied (least privilege working):

```sql
INSERT INTO shop.orders VALUES (9999, now(), 'Ha Noi', 'Banh mi', 1, 25000);
-- => ACCESS_DENIED
```

## 7. Practice Exam Questions (with answers)

> Exam-style, original questions (not leaked exam content).

**Q1.** Which statement creates a user authenticated by SHA-256 and restricts it to the local machine?
- A) `CREATE USER u IDENTIFIED BY '<pwd>' HOST 'localhost';`
- B) `CREATE USER u IDENTIFIED WITH sha256_password BY '<pwd>' HOST LOCAL;`
- C) `CREATE USER u PASSWORD sha256 HOST LOCAL;`
- D) `ADD USER u WITH sha256 HOST LOCAL;`

**Answer: B.** `IDENTIFIED WITH sha256_password BY '<pwd>'` is the correct auth clause and `HOST LOCAL` restricts
to loopback.

**Q2.** A role was granted to a user but the user reports no extra permissions. Most likely cause?
**Answer:** The role is not active. Granted roles require `SET ROLE`, a `DEFAULT ROLE`, or `SET DEFAULT ROLE`.

**Q3.** Which command lists a user's effective inherited privileges?
**Answer:** `SHOW GRANTS FOR <user>`. (`system.grants` gives the raw grant rows.)

**Q4.** Where does ClickHouse store SQL-created users by default?
- A) `config.xml`
- B) `users.xml`
- C) the directory set by `access_control_path` (default `/var/lib/clickhouse/access/`)
- D) ZooKeeper only

**Answer: C.**

**Q5.** Which privilege is required to run `ALTER TABLE ... ADD COLUMN`?
**Answer:** `ALTER` on the table (in addition to being able to see it).

**Q6.** True/False: A user may be defined in both `users.xml` and as a SQL user with the same name.
**Answer: False.** Names must be unique across the sources; a duplicate is a configuration conflict.

**Q7.** Why prefer `sha256_password` over `plaintext_password`?
**Answer:** Both store a hash, but `plaintext_password` is documented for testing and is weaker operationally;
`sha256_password` is the production-recommended method.

## 8. References

- ClickHouse docs — *Access rights* / *SQL-driven access control*.
- ClickHouse docs — `CREATE USER`, `CREATE ROLE`, `GRANT`, `REVOKE`, `system.grants`.
- Next topic: [`02-row-and-column-policies.md`](02-row-and-column-policies.md)
- Module index: [`README.md`](README.md)
