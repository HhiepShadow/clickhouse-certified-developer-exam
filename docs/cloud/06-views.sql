-- Use an empty, independent source so that the initial load fires both views once.
CREATE TABLE ccd_lab.stream AS ccd_lab.orders;
CREATE TABLE ccd_lab.large_orders (id UInt32, amount UInt64) ENGINE = MergeTree ORDER BY id;
CREATE MATERIALIZED VIEW ccd_lab.mv_large TO ccd_lab.large_orders AS
SELECT order_id AS id, toUInt64(quantity * unit_price) AS amount
FROM ccd_lab.stream WHERE quantity >= 5;
CREATE TABLE ccd_lab.daily (day Date, city LowCardinality(String), revenue UInt64, n UInt64)
ENGINE = SummingMergeTree ORDER BY (day, city);
CREATE MATERIALIZED VIEW ccd_lab.mv_daily TO ccd_lab.daily AS
SELECT toDate(order_time) AS day, city, sum(quantity * unit_price) AS revenue, count() AS n
FROM ccd_lab.stream GROUP BY day, city;
INSERT INTO ccd_lab.stream SELECT * FROM ccd_lab.orders WHERE order_id <= 1000;
INSERT INTO ccd_lab.stream SELECT * FROM ccd_lab.orders WHERE order_id > 1000;
SELECT sum(n), sum(revenue) FROM ccd_lab.daily;
SELECT count(), sum(amount) FROM ccd_lab.large_orders;
