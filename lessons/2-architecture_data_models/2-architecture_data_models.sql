-- Use a fresh lab database. The script stops if it already exists.
CREATE DATABASE ccd_keys;
CREATE TABLE ccd_keys.events
(
    country LowCardinality(String),
    event_type LowCardinality(String),
    event_time DateTime('UTC'),
    user_id UInt64
)
ENGINE = MergeTree ORDER BY (country, event_type, event_time);

INSERT INTO ccd_keys.events
SELECT if(number % 10 = 0, 'VN', 'JP'),
       if(intDiv(number, 10) % 4 = 0, 'buy', 'view'),
       toDateTime(1704067200 + number, 'UTC'), number
FROM numbers(2000000);

EXPLAIN indexes = 1 SELECT count() FROM ccd_keys.events
WHERE country = 'VN' AND event_type = 'buy';
EXPLAIN indexes = 1 SELECT count() FROM ccd_keys.events WHERE user_id = 123;
SELECT count(), countIf(country = 'VN' AND event_type = 'buy'), countIf(user_id = 123)
FROM ccd_keys.events;
