CREATE TABLE ccd_lab.inventory (sku UInt32, units Int64, sign Int8)
ENGINE = CollapsingMergeTree(sign) ORDER BY sku;
INSERT INTO ccd_lab.inventory VALUES (1,10,1),(2,4,1);
INSERT INTO ccd_lab.inventory VALUES (1,10,-1),(1,7,1),(2,4,-1);
SELECT sku, sum(units * sign) AS current_units, sum(sign) AS balance
FROM ccd_lab.inventory GROUP BY sku HAVING balance > 0;
SELECT sku FROM ccd_lab.inventory GROUP BY sku HAVING sum(sign) NOT IN (0,1);
