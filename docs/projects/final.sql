-- 1. Một snapshot ban đầu và hai bản sửa đến trái thứ tự.
CREATE TABLE ccd_lab.history
(
    id UInt32, city LowCardinality(String), day Date, amount Int64, cancelled UInt8, ver UInt32
) ENGINE = ReplacingMergeTree(ver) ORDER BY id;
INSERT INTO ccd_lab.history
SELECT order_id, city, toDate(order_time), toInt64(quantity * unit_price), 0, 1 FROM ccd_lab.orders;
INSERT INTO ccd_lab.history VALUES
    (1,'Ha Noi','2026-01-01',75000,0,3),
    (1,'Ha Noi','2026-01-01',90000,0,2),
    (2,'Da Nang','2026-01-01',70000,1,2);

-- 2. Sổ điều chỉnh chỉ nhận sự kiện đã đối soát. Kết nối MV trước khi phát dữ liệu.
CREATE TABLE ccd_lab.ledger (id UInt32, city LowCardinality(String), day Date, delta Int64, dn Int64)
ENGINE = MergeTree ORDER BY (city, day, id);
CREATE TABLE ccd_lab.net (day Date, city LowCardinality(String), sales Int64, n Int64)
ENGINE = SummingMergeTree ORDER BY (day, city);
CREATE MATERIALIZED VIEW ccd_lab.mv_net TO ccd_lab.net AS
SELECT day, city, sum(delta) AS sales, sum(dn) AS n FROM ccd_lab.ledger GROUP BY day, city;
INSERT INTO ccd_lab.ledger
SELECT order_id, city, toDate(order_time), toInt64(quantity * unit_price), 1 FROM ccd_lab.orders;
-- 3. Sinh chênh lệch so với bút toán đã có, kể cả khi giá trị mới bằng 0.
INSERT INTO ccd_lab.ledger
SELECT h.id, h.city, h.day, if(h.cancelled, 0, h.amount) - l.booked AS change_amount,
       1 - toInt64(h.cancelled) - l.booked_count AS change_count
FROM (SELECT * FROM ccd_lab.history FINAL) AS h
INNER JOIN (SELECT id, sum(delta) AS booked, sum(dn) AS booked_count FROM ccd_lab.ledger GROUP BY id) AS l
ON h.id = l.id WHERE change_amount != 0 OR change_count != 0;

-- 4. Đối chiếu đầy đủ từng ngày và thành phố. Kết quả rỗng nếu khớp.
SELECT day, city, sum(v), sum(k) FROM
(
    SELECT day, city, amount AS v, toInt64(1) AS k FROM ccd_lab.history FINAL WHERE cancelled = 0
    UNION ALL
    SELECT day, city, -sales, -n FROM ccd_lab.net
)
GROUP BY day, city HAVING sum(v) != 0 OR sum(k) != 0;
SELECT count() FROM ccd_lab.ledger;
SELECT sum(n), sum(sales) FROM ccd_lab.net;
SELECT city, sum(sales) AS net_sales FROM ccd_lab.net GROUP BY city ORDER BY net_sales DESC;
