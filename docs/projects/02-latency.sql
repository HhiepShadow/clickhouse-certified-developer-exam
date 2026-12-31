CREATE TABLE ccd_lab.requests (id UInt64, tenant UInt16, ms UInt32)
ENGINE = MergeTree ORDER BY (tenant, id);
CREATE TABLE ccd_lab.latency (tenant UInt16, p95 AggregateFunction(quantileExact(0.95), UInt32))
ENGINE = AggregatingMergeTree ORDER BY tenant;
CREATE MATERIALIZED VIEW ccd_lab.mv_latency TO ccd_lab.latency AS
SELECT tenant, quantileExactState(0.95)(ms) AS p95 FROM ccd_lab.requests GROUP BY tenant;
INSERT INTO ccd_lab.requests SELECT number, number % 2, number % 100 FROM numbers(10000);
INSERT INTO ccd_lab.requests SELECT number + 10000, number % 2, 1000 FROM numbers(200);
SELECT tenant, quantileExactMerge(0.95)(p95) AS rollup FROM ccd_lab.latency GROUP BY tenant ORDER BY tenant;
SELECT tenant, quantileExact(0.95)(ms) AS raw_p95 FROM ccd_lab.requests GROUP BY tenant ORDER BY tenant;
