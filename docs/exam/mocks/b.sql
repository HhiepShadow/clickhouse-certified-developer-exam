-- 1. Đọc file trên máy chạy client.
CREATE DATABASE ccd_b;
CREATE TABLE ccd_b.raw (id UInt64, tenant UInt64, epoch UInt64, path String, ms UInt64)
ENGINE = MergeTree ORDER BY id;
INSERT INTO ccd_b.raw FROM INFILE 'ccd_events.parquet' FORMAT Parquet;
SELECT min(id), max(id), uniqExact(id) FROM ccd_b.raw; -- 0 59999 60000

-- 2. Khóa phục vụ bộ lọc, chuyển đơn vị thời gian ngay khi nạp.
CREATE TABLE ccd_b.events (id UInt64, tenant UInt8, ts DateTime('UTC'), path LowCardinality(String), ms UInt16)
ENGINE = MergeTree ORDER BY (tenant, ts);
INSERT INTO ccd_b.events SELECT id, toUInt8(tenant), toDateTime(epoch,'UTC'), lower(path), toUInt16(ms) FROM ccd_b.raw;
SHOW CREATE TABLE ccd_b.events;
SELECT min(ts), max(ts) FROM ccd_b.events; -- 2024-01-01 00:00:00 đến 16:39:59 UTC

-- 3. Chỉ đọc một object công khai.
CREATE TABLE ccd_b.trips (id UInt64, passengers UInt16) ENGINE = MergeTree ORDER BY id;
INSERT INTO ccd_b.trips SELECT toUInt64(trip_id), toUInt16(passenger_count)
FROM s3('https://datasets-documentation.s3.eu-west-3.amazonaws.com/nyc-taxi/trips_0.gz', NOSIGN, 'TabSeparatedWithNames')
LIMIT 500;
SELECT count() FROM ccd_b.trips; -- 500

-- 4. Dùng khoảng nửa mở để tránh đếm hai lần ở ranh giới.
SELECT toStartOfInterval(ts, INTERVAL 15 MINUTE, 'UTC') AS bucket, count(), uniqExact(tenant)
FROM ccd_b.events WHERE ts >= '2024-01-01 00:00:00' AND ts < '2024-01-01 01:00:00'
AND position(path,'error') > 0 GROUP BY bucket ORDER BY bucket; -- 4 nhóm, mỗi nhóm 180 và 4

-- 5. Giá trị 0..99 lặp đều.
SELECT min(ms), max(ms), avg(ms), quantileExact(0.95)(ms) FROM ccd_b.events; -- 0 99 49.5 95
SELECT tenant, avg(ms) AS latency FROM ccd_b.events GROUP BY tenant ORDER BY latency DESC LIMIT 1; -- 3 51

-- 6. Kiểu đối số State phải khớp đích. Không lấy trung bình các giá trị trung bình.
CREATE TABLE ccd_b.stats
(
    day Date, tenant UInt8, paths AggregateFunction(uniqExact, String), latency AggregateFunction(avg, UInt16)
) ENGINE = AggregatingMergeTree ORDER BY (day, tenant);
CREATE MATERIALIZED VIEW ccd_b.mv_stats TO ccd_b.stats AS
SELECT toDate(ts) AS day, tenant, uniqExactState(toString(path)) AS paths, avgState(ms) AS latency
FROM ccd_b.events GROUP BY day, tenant;
INSERT INTO ccd_b.stats
SELECT toDate(ts) AS day, tenant, uniqExactState(toString(path)), avgState(ms)
FROM ccd_b.events GROUP BY day, tenant;
SELECT day, tenant, uniqExactMerge(paths), avgMerge(latency) FROM ccd_b.stats
GROUP BY day, tenant ORDER BY tenant; -- 2 đường dẫn mỗi tenant, trung bình 48,49,50,51

-- 7. epoch tăng theo id nên khoảng minmax hẹp.
EXPLAIN indexes = 1 SELECT count() FROM ccd_b.raw WHERE epoch < 1704068200;
ALTER TABLE ccd_b.raw ADD INDEX ix_epoch epoch TYPE minmax GRANULARITY 1;
ALTER TABLE ccd_b.raw MATERIALIZE INDEX ix_epoch SETTINGS mutations_sync = 1;
EXPLAIN indexes = 1 SELECT count() FROM ccd_b.raw WHERE epoch < 1704068200;
SELECT count() FROM ccd_b.raw WHERE epoch < 1704068200; -- 1000

-- 8. Mỗi dòng âm sao chép đúng giá trị cũ.
CREATE TABLE ccd_b.slots (tenant UInt8, slots Int64, sign Int8) ENGINE = CollapsingMergeTree(sign) ORDER BY tenant;
INSERT INTO ccd_b.slots VALUES (1,40,1),(2,20,1);
INSERT INTO ccd_b.slots VALUES (1,40,-1),(1,25,1),(1,25,-1),(1,15,1),(2,20,-1);
SELECT tenant, sum(slots * sign) FROM ccd_b.slots GROUP BY tenant HAVING sum(sign) > 0; -- 1 15

-- 9. Phiên bản quyết định kết quả, bất kể thứ tự đến.
CREATE TABLE ccd_b.revised (id UInt64, ver UInt32, ms UInt16) ENGINE = ReplacingMergeTree(ver) ORDER BY id;
INSERT INTO ccd_b.revised VALUES (9,2,30),(9,1,70);
SELECT * FROM ccd_b.revised FINAL; -- 9 2 30

-- 10. Chờ mask có hiệu lực trước khi kiểm tra.
CREATE TABLE ccd_b.scratch (id UInt64) ENGINE = MergeTree ORDER BY id;
INSERT INTO ccd_b.scratch SELECT id FROM ccd_b.raw WHERE id < 100;
DELETE FROM ccd_b.scratch WHERE id < 20 SETTINGS lightweight_deletes_sync = 1;
SELECT min(id), max(id), count() FROM ccd_b.scratch; -- 20 99 80
