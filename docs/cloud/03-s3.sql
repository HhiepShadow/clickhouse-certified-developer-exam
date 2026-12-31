-- Public example from ClickHouse's S3 integration guide. Inspect headers first.
DESCRIBE TABLE s3('https://datasets-documentation.s3.eu-west-3.amazonaws.com/nyc-taxi/trips_0.gz', NOSIGN, 'TabSeparatedWithNames');
CREATE TABLE ccd_lab.taxi (id UInt64, passengers UInt16)
ENGINE = MergeTree ORDER BY id;
INSERT INTO ccd_lab.taxi
SELECT toUInt64(trip_id), toUInt16(passenger_count)
FROM s3('https://datasets-documentation.s3.eu-west-3.amazonaws.com/nyc-taxi/trips_0.gz', NOSIGN, 'TabSeparatedWithNames')
LIMIT 1000;
SELECT count(), min(id), max(id) FROM ccd_lab.taxi;
