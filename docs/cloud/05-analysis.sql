SELECT toStartOfInterval(order_time, INTERVAL 6 HOUR) AS bucket,
       count(), uniqExact(product), min(quantity), max(quantity),
       avg(quantity), sum(quantity * unit_price), quantileExact(0.9)(quantity)
FROM ccd_lab.orders
WHERE order_time >= '2026-01-01 00:00:00' AND order_time < '2026-01-02 00:00:00'
GROUP BY bucket ORDER BY bucket;
SELECT count(), sum(quantity * unit_price) FROM ccd_lab.orders
WHERE positionCaseInsensitive(product, 'PHE') > 0;
