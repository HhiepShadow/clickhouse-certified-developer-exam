CREATE VIEW ccd_lab.sales_kpi AS
SELECT city, product, sum(quantity * unit_price) AS revenue, sum(quantity) AS units,
       row_number() OVER (PARTITION BY city ORDER BY sum(quantity * unit_price) DESC, product ASC) AS pos
FROM ccd_lab.orders GROUP BY city, product;
SELECT * FROM ccd_lab.sales_kpi WHERE pos = 1 ORDER BY city;
SELECT count(), sum(units), sum(revenue) FROM ccd_lab.sales_kpi;
