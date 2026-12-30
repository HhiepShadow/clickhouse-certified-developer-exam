# Curated References

> A short, high-signal list of **official and authoritative** ClickHouse resources, and what each
> is actually good for. Prefer official sources for anything you will rely on in production or in
> the exam.

---

## 1. Official documentation

| Resource | URL | Good for | Notes |
| --- | --- | --- | --- |
| **ClickHouse Docs** | <https://clickhouse.com/docs> | The primary, versioned reference for every feature, setting, function, and engine | Has a version switcher — always check you are reading the version you run. |
| **SQL reference** | <https://clickhouse.com/docs/en/sql-reference> | `SELECT`, functions, types, statements, data types | The place to confirm exact syntax (e.g. window frames, `-Merge` combinators). |
| **Engines reference** | <https://clickhouse.com/docs/en/engines/table-engines> | MergeTree family and all table engines | Authoritative for engine semantics (`Replacing`, `Summing`, `Distributed`, `Kafka`). |
| **System tables** | <https://clickhouse.com/docs/en/operations/system-tables> | `system.query_log`, `system.parts`, `system.mutations`, etc. | For operations/monitoring questions and real troubleshooting. |
| **Settings reference** | <https://clickhouse.com/docs/en/operations/settings> | Every server/query/insert setting | Settings change between versions — verify. |

---

## 2. ClickHouse Academy (training & certification)

| Resource | URL | Good for |
| --- | --- | --- |
| **ClickHouse Academy** | <https://clickhouse.com/learn> | Official courses, labs, and the **certification** page |
| **Certification details** | on the Academy page | Current exam format, price, registration, and prerequisites |

> ⚠️ The Academy page is the **single source of truth** for the exam's current format (question
> count, duration, passing score, delivery). Always verify there before booking; this repo's exam
> module explains the *knowledge domains*, which are stable, but not the changing logistics.

---

## 3. Playground & hands-on

| Resource | URL | Good for | Notes |
| --- | --- | --- | --- |
| **play.clickhouse.com** | <https://play.clickhouse.com> | Free, no-install experimentation against real public datasets | Use user `play` with an empty password (via the SQL console or `clickhouse-client` at `play.clickhouse.com:9440`). Great for practising SQL quickly. |
| **ClickHouse Fiddle** | <https://fiddle.clickhouse.com> | Shareable SQL snippets with sample data | Handy for reproducing a question or bug in isolation. |
| **`clickhouse-local`** | bundled with the binary | Running SQL over local files with no server | Ideal offline practice. |

---

## 4. Code, examples, and integrations

| Resource | URL | Good for |
| --- | --- | --- |
| **ClickHouse GitHub** | <https://github.com/ClickHouse/ClickHouse> | Source, releases, the issue tracker, and settings/parts of the implementation |
| **`examples` in the repo** | under the repo's docs/examples | Runnable configs and queries |
| **ClickHouse integrations** | <https://clickhouse.com/docs/en/integrations> | Kafka, JDBC/ODBC, BI tools, and language clients (`clickhouse_connect`, Go, Java, etc.) |
| **Python `clickhouse-connect`** | <https://github.com/ClickHouse/clickhouse-connect> | The modern Python client used in this repo's labs |

---

## 5. Learning, news, and community

| Resource | URL | Good for |
| --- | --- | --- |
| **ClickHouse Blog** | <https://clickhouse.com/blog> | Engineering deep dives, benchmarks, release notes, and "how we store data" explainers |
| **ClickHouse Cloud docs** | <https://clickhouse.com/docs/en/cloud> | Cloud-specific behaviour: scaling, backups, service configuration |
| **Community Slack** | linked from the site | Getting-unstuck quickly |
| **ClickHouse Cloud quick start** | <https://clickhouse.com/docs/en/quick-start> | Signing up and running your first query in minutes |

---

## 6. How to use these while studying

- For every concept in the `docs/` modules, confirm the **exact syntax** in the official SQL/
  engines reference — exam questions often hinge on a clause or argument order.
- Practise anything interactive on **play.clickhouse.com** or **`clickhouse-local`** rather than
  only reading; recall beats recognition.
- Treat the **blog** as optional depth (great for "why", not needed for "how").
- Book and re-check the exam on the **ClickHouse Academy** page.

---

## 7. Related

- [Glossary](glossary.md)
- [Exam hub](../exam/README.md)
- [Repo docs index](../README.md)
