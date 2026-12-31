# Mock B — Telemetry and capacity

120 minutes · 100 points · [Create the input file first](README.md)

The local Parquet file contains unsigned integers id, tenant, epoch (Unix seconds), ms and a string path. The feed has four tenants, 60,000 events and IDs starting at zero. Preserve raw data.

1. **Local ingest (8)** Create database `ccd_b`. Load the file into a raw MergeTree matching the input fields. Verify the ID range and unique count.
2. **Model and transform (12)** Create an events table for tenant equality and time range filters. Use UInt8 tenant, UInt16 latency, UInt64 ID, UTC DateTime ts, and a low-cardinality path. Populate from raw while lowercasing path and converting epoch to UTC. Show the key and time range.
3. **Object storage (10)** Load 500 trips from `https://datasets-documentation.s3.eu-west-3.amazonaws.com/nyc-taxi/trips_0.gz` into a separate table with UInt64 trip ID and UInt16 passenger count. Use anonymous S3 and tab-separated input with headers. Verify the count.
4. **Time series (10)** During the first UTC hour of 2024, count paths containing 'error' in 15-minute buckets and report exact distinct tenants. Sort chronologically.
5. **Latency (8)** Report minimum, maximum, average and exact p95 latency across all events. Find the tenant with highest mean latency.
6. **Aggregate states (14)** Build an AggregatingMergeTree target and incremental materialized view for daily exact unique paths and average latency per tenant. Backfill existing events once while writes are paused. Return finalized metrics sorted by tenant.
7. **Pruning (10)** Add a minmax index on epoch to raw, one granule per index block. Build it for existing data. Compare plans for epoch below 1704068200 before and after. Return the matching count.
8. **Frequent updates (12)** Use CollapsingMergeTree to track available slots. Start tenant 1 with 40 and tenant 2 with 20. Change tenant 1 to 25, then 15. Remove tenant 2. Return active totals correctly even before merges.
9. **Corrections (8)** Use ReplacingMergeTree to resolve revised latency for ID 9. Receive version 2 at 30 ms, then version 1 at 70 ms. Return only the winning row immediately.
10. **Retention (8)** Copy the first 100 raw IDs into a scratch table. Delete IDs below 20 using lightweight syntax. Verify the minimum, maximum and remaining count.
