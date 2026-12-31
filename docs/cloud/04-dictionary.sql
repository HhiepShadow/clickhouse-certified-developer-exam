CREATE TABLE ccd_lab.geo (city String, region String) ENGINE = MergeTree ORDER BY city;
INSERT INTO ccd_lab.geo VALUES ('Ha Noi','North'), ('Da Nang','Central'), ('TP HCM','South');
CREATE DICTIONARY ccd_lab.regions (city String, region String)
PRIMARY KEY city
SOURCE(CLICKHOUSE(DB 'ccd_lab' TABLE 'geo' USER 'ccd_reader' PASSWORD '<reader_password>'))
LAYOUT(COMPLEX_KEY_HASHED())
LIFETIME(300);
SELECT dictGetOrDefault('ccd_lab.regions','region',toString(city),'Unknown') AS area,
       sum(quantity * unit_price) AS revenue
FROM ccd_lab.orders GROUP BY area ORDER BY revenue DESC;
SELECT dictHas('ccd_lab.regions','Hue'), dictGetOrDefault('ccd_lab.regions','region','Hue','Unknown');
