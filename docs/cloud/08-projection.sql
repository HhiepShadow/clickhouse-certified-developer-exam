EXPLAIN indexes = 1, projections = 1 SELECT sum(id) FROM ccd_lab.logs WHERE client = 42;
ALTER TABLE ccd_lab.logs ADD PROJECTION by_client (SELECT * ORDER BY (client, id));
ALTER TABLE ccd_lab.logs MATERIALIZE PROJECTION by_client SETTINGS mutations_sync = 1;
EXPLAIN indexes = 1, projections = 1 SELECT sum(id) FROM ccd_lab.logs WHERE client = 42;
SELECT count(), sum(id) FROM ccd_lab.logs WHERE client = 42;
