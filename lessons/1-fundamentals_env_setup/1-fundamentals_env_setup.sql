-- Lesson 1 - Fundamentals & environment setup: first queries.
-- Re-runnable: no session-level USE, all names are fully qualified,
-- DDL is idempotent and the table is reloaded before querying.

SELECT version();

CREATE DATABASE IF NOT EXISTS hoc;

CREATE TABLE IF NOT EXISTS hoc.diem
(
    ten  String,
    mon  String,
    diem Float32,
    ngay Date
)
ENGINE = MergeTree
ORDER BY (mon, ten);

TRUNCATE TABLE hoc.diem;

INSERT INTO hoc.diem VALUES
('An',  'Toan', 8.5, '2026-01-01'),
('Bao', 'Toan', 9.0, '2026-01-01'),
('Cao', 'Toan', 7.5, '2026-01-01'),
('Chi', 'Toan', 8.0, '2026-01-01');

SELECT *
FROM hoc.diem
ORDER BY ten;

SELECT mon, count() AS so_bai, AVG(diem) AS diem_trung_binh
FROM hoc.diem
GROUP BY mon
ORDER BY diem_trung_binh DESC;

SELECT sum(number) FROM numbers(1_000_000_000);

# Find max point of each student
SELECT ten, MAX(diem) AS max_diem
FROM hoc.diem
GROUP BY ten;