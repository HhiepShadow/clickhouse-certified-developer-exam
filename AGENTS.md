# Repository Guidelines

## Project Structure

This workspace combines ClickHouse Certified Developer study materials with a local database lab.

- Start at `docs/README.md` for English topic guides, hands-on exercises in `docs/labs/`, and practice questions in `docs/exam/`.
- Keep Vietnamese lessons in `lessons/`. Pair each lesson's `README.md` with its SQL script and place diagrams in `images/`.
- Use `SQL/` for standalone queries and `don_hang.csv` for sample orders.
- `docker-compose.yaml` runs ClickHouse 26.8 and mounts `config/lab.xml` read-only.

## Local Development

Run commands from the repository root. No build step is required. Set `CLICKHOUSE_PASSWORD` and `CLICKHOUSE_DEFAULT_ACCESS_MANAGEMENT` in the ignored `.env` file. Keep credentials and API key files out of commits.

- `docker compose config --quiet` validates the Compose configuration.
- `docker compose up -d` starts the lab. Run `docker compose ps` and wait for a healthy status.
- Open `http://localhost:8123/play` to run SQL. Native clients connect on host port `19000`.
- `docker compose down` stops the lab and preserves data. Adding `-v` deletes the data volume.

## Style and Naming

Use numbered, lowercase paths such as `docs/05-querying/01-select-fundamentals.md`. Match lesson script names to their directory, as in `1-fundamentals_env_setup.sql`. Update the relevant README links when adding or moving material.

Capitalize SQL keywords, indent column definitions with four spaces, and terminate statements with semicolons. Use fully qualified table names and `IF NOT EXISTS` for repeatable setup. Flag destructive statements such as `TRUNCATE` before readers run them.

## Testing

Validation is manual. Run changed SQL twice in a disposable local lab and compare both results with the documented output. For example, Lesson 1 should return four rows from `hoc.diem` after each reload. Preview Markdown and check relative links and images.

For the optional Cloud smoke test, set `HOST`, `USER_NAME`, and `PASSWORD` in `.env`. In a Python 3.12+ virtual environment, run `python -m pip install -r requirements.txt`, then `python lab_clickhouse_connect.py`. Expect a result of `1`.

## Commits and Pull Requests

History uses brief, plain-language subjects. Name the affected topic and action, for example `Add MergeTree ordering exercise`. In pull requests, summarize the learning goal, link related issues, and report validation results. Include screenshots when changing diagrams or UI walkthroughs.
