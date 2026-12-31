-- OUTFILE writes on the client. Use new filenames on a fresh run.
SELECT order_id AS id, product AS label FROM ccd_lab.orders ORDER BY order_id LIMIT 10
INTO OUTFILE 'ccd_products.tsv' FORMAT TSVWithNames;
CREATE TABLE ccd_lab.products (id UInt32, label String) ENGINE = MergeTree ORDER BY id;
INSERT INTO ccd_lab.products FROM INFILE 'ccd_products.tsv' FORMAT TSVWithNames;
SELECT id, lower(label) AS label_lower FROM ccd_lab.products
INTO OUTFILE 'ccd_products.parquet' FORMAT Parquet;
CREATE TABLE ccd_lab.labels (id UInt32, label_lower String) ENGINE = MergeTree ORDER BY id;
INSERT INTO ccd_lab.labels FROM INFILE 'ccd_products.parquet' FORMAT Parquet;
SELECT count(), sum(id), countIf(label_lower != lower(label))
FROM ccd_lab.labels INNER JOIN ccd_lab.products USING (id);
