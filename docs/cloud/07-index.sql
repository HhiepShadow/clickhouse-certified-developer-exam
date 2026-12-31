CREATE TABLE ccd_lab.logs (id UInt64, segment UInt32, client UInt32)
ENGINE = MergeTree ORDER BY id;
INSERT INTO ccd_lab.logs SELECT number, intDiv(number, 8192), number % 10000 FROM numbers(262144);
EXPLAIN indexes = 1 SELECT count() FROM ccd_lab.logs WHERE segment = 7;
ALTER TABLE ccd_lab.logs ADD INDEX seg_idx segment TYPE set(8) GRANULARITY 1;
ALTER TABLE ccd_lab.logs MATERIALIZE INDEX seg_idx SETTINGS mutations_sync = 1;
EXPLAIN indexes = 1 SELECT count() FROM ccd_lab.logs WHERE segment = 7;
SELECT count() FROM ccd_lab.logs WHERE segment = 7;
