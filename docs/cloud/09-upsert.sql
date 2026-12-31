CREATE TABLE ccd_lab.status (id UInt32, state String, ver UInt32)
ENGINE = ReplacingMergeTree(ver) ORDER BY id;
INSERT INTO ccd_lab.status VALUES (1,'new',1),(2,'test',1);
INSERT INTO ccd_lab.status VALUES (1,'paid',3),(1,'pending',2);
SELECT * FROM ccd_lab.status FINAL ORDER BY id;
DELETE FROM ccd_lab.status WHERE id = 2 SETTINGS lightweight_deletes_sync = 1;
SELECT * FROM ccd_lab.status FINAL;
