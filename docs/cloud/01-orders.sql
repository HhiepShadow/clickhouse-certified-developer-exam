-- Run from the repository root in clickhouse-client. Use a fresh database.
CREATE DATABASE ccd_lab;
CREATE TABLE ccd_lab.orders
(
    order_id UInt32,
    order_time DateTime('Asia/Ho_Chi_Minh'),
    city LowCardinality(String),
    product LowCardinality(String),
    quantity UInt8,
    unit_price UInt32
)
ENGINE = MergeTree ORDER BY (city, order_time, order_id);
INSERT INTO ccd_lab.orders FROM INFILE 'don_hang.csv' FORMAT CSVWithNames;
SELECT count(), uniqExact(order_id), sum(quantity), sum(quantity * unit_price)
FROM ccd_lab.orders;
