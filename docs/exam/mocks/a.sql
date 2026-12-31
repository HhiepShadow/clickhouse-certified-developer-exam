-- 1. Khóa bắt đầu với city để thu hẹp khoảng thời gian trong từng thành phố.
CREATE DATABASE ccd_a;
CREATE TABLE ccd_a.orders
(
    order_id UInt32, order_time DateTime('Asia/Ho_Chi_Minh'),
    city LowCardinality(String), product LowCardinality(String),
    quantity UInt8, unit_price UInt32
) ENGINE = MergeTree ORDER BY (city, order_time, order_id);
SHOW CREATE TABLE ccd_a.orders;

-- 2. Chỉ nạp một lần vào bảng trống. Phát hiện trùng bằng số ID.
INSERT INTO ccd_a.orders FROM INFILE 'don_hang.csv' FORMAT CSVWithNames;
SELECT count(), uniqExact(order_id), sum(quantity * unit_price),
       throwIf(count() != 2000 OR uniqExact(order_id) != 2000)
FROM ccd_a.orders; -- 2000, 2000, 220140000, 0

-- 3. Thay mật khẩu trong bản sao riêng như lab 04. Cần SELECT trên ccd_a.geo.
CREATE TABLE ccd_a.geo (city String, region String) ENGINE = MergeTree ORDER BY city;
INSERT INTO ccd_a.geo VALUES ('Ha Noi','N'),('Da Nang','C'),('TP HCM','S');
CREATE DICTIONARY ccd_a.regions (city String, region String) PRIMARY KEY city
SOURCE(CLICKHOUSE(DB 'ccd_a' TABLE 'geo' USER 'ccd_reader' PASSWORD '<reader_password>'))
LAYOUT(COMPLEX_KEY_HASHED()) LIFETIME(300);
SELECT dictGet('ccd_a.regions','region',toString(city)) AS area, sum(quantity * unit_price) AS gross
FROM ccd_a.orders GROUP BY area ORDER BY gross DESC; -- S 74690000, N 72855000, C 72595000
SELECT dictGetOrDefault('ccd_a.regions','region','Hue','?');

-- 4. Lọc trước khi gom nhóm. Tuần đầu có thể bắt đầu từ năm trước.
SELECT toMonday(order_time) AS week_start, sum(quantity), sum(quantity * unit_price)
FROM ccd_a.orders WHERE order_time >= '2026-01-01' AND order_time < '2026-02-01'
AND positionCaseInsensitive(product,'PH') > 0 GROUP BY week_start ORDER BY week_start;

-- 5 tuần theo thứ tự có 135, 245, 314, 282, 225 món.
-- 5. quantileExact tránh lấy mẫu.
SELECT city, uniqExact(product), round(avg(quantity),2), quantileExact(0.9)(quantity)
FROM ccd_a.orders GROUP BY city ORDER BY city;

-- Mỗi thành phố có 4 sản phẩm, p90 là 5. Trung bình 3.02, 3.00, 3.04.
-- 6. Tạo MV trước khi nạp để nhận đủ mọi block.
CREATE TABLE ccd_a.stage AS ccd_a.orders;
CREATE TABLE ccd_a.big (id UInt32, gross UInt64) ENGINE = MergeTree ORDER BY id;
CREATE MATERIALIZED VIEW ccd_a.route TO ccd_a.big AS
SELECT order_id AS id, quantity * unit_price AS gross FROM ccd_a.stage WHERE quantity * unit_price >= 200000;
INSERT INTO ccd_a.stage SELECT * FROM ccd_a.orders;
SELECT count(), (SELECT countIf(quantity * unit_price >= 200000) FROM ccd_a.orders) FROM ccd_a.big;

-- Cả hai số đếm đều là 217.
-- 7. Backfill trực tiếp vào đích khi nguồn tạm dừng ghi.
CREATE TABLE ccd_a.days (day Date, gross UInt64) ENGINE = SummingMergeTree ORDER BY day;
CREATE MATERIALIZED VIEW ccd_a.rollup TO ccd_a.days AS
SELECT toDate(order_time) AS day, sum(quantity * unit_price) AS gross FROM ccd_a.stage GROUP BY day;
INSERT INTO ccd_a.days SELECT toDate(order_time) AS day, sum(quantity * unit_price) FROM ccd_a.stage GROUP BY day;
INSERT INTO ccd_a.stage VALUES (90001,'2026-03-01 09:00:00','Ha Noi','Ca phe',2,35000);
SELECT sum(gross) FROM ccd_a.days; -- 220210000

-- 8. Với một granule, optimizer có thể giữ bảng gốc. Xem ReadFromMergeTree.
ALTER TABLE ccd_a.orders ADD PROJECTION by_product (SELECT * ORDER BY (product, order_time));
ALTER TABLE ccd_a.orders MATERIALIZE PROJECTION by_product SETTINGS mutations_sync = 1;
EXPLAIN indexes = 1, projections = 1 SELECT sum(quantity) FROM ccd_a.orders WHERE product = 'Tra sua';

-- 9. Khóa không chứa trạng thái hoặc phiên bản.
CREATE TABLE ccd_a.states (id UInt32, status String, ver UInt32) ENGINE = ReplacingMergeTree(ver) ORDER BY id;
INSERT INTO ccd_a.states VALUES (7,'new',1),(7,'paid',3),(7,'shipped',2);
SELECT * FROM ccd_a.states FINAL; -- 7 paid 3

-- 10. Dùng bảng riêng không có projection.
CREATE TABLE ccd_a.sample_ids (id UInt32) ENGINE = MergeTree ORDER BY id;
INSERT INTO ccd_a.sample_ids SELECT order_id FROM ccd_a.orders WHERE order_id <= 10;
DELETE FROM ccd_a.sample_ids WHERE id % 2 = 0 SETTINGS lightweight_deletes_sync = 1;
SELECT id FROM ccd_a.sample_ids ORDER BY id; -- 1 3 5 7 9
