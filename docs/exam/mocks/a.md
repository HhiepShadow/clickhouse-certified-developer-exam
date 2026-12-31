# Mock A — Retail analytics

120 minutes · 100 points · [Setup and grading](README.md)

An order occupies one row. Prices are integer VND. All timestamps are Vietnam local time. Keep the original orders unchanged.

1. **Model (10)** Create database `ccd_a` and a MergeTree table `orders` matching the CSV header. Use unsigned integer IDs, quantities and prices, dictionary-encoded dimensions and an explicit time zone. Optimize the key for city equality followed by a time range. Show the DDL.
2. **Load (8)** Read the local CSV with its header through the native client. Report row count, distinct order IDs and gross sales. Raise an error if the counts indicate duplicate IDs.
3. **Enrich (12)** Create a lookup table and a dictionary keyed by city. Map Ha Noi to N, Da Nang to C and TP HCM to S. Return gross sales per region descending and demonstrate a fallback of '?' for Hue.
4. **Analyze (10)** For January 2026 only, find products containing 'PH' case-insensitively. Return weekly totals of units and revenue by Monday start date in chronological order.
5. **Distribution (8)** Per city, return exact distinct product count, mean quantity rounded to two decimals and exact 90th percentile of quantity. Sort by city.
6. **Route (10)** Create an empty staging table like orders. Build a non-aggregating incremental materialized view into a separate table holding only order ID and gross sales for rows worth at least 200000 VND. Load orders into staging once and reconcile counts.
7. **Roll up (14)** After task 6, build an incremental daily revenue view on staging with a SummingMergeTree target. Backfill without duplicates while writes are paused. Insert a new staging row (90001, 2026-03-01 09:00:00, Ha Noi, Ca phe, 2, 35000). Show total revenue, including the new order.
8. **Optimize (10)** Add a projection sorted by product and time to orders. Materialize historical data. Show the plan for a query summing quantity for Tra sua. Explain whether it was selected.
9. **Upsert (10)** Model order status by ID with ReplacingMergeTree. Receive order 7 as new at version 1, paid at 3 and shipped at 2, in that order. Return the correct latest status without waiting for merges.
10. **Delete (8)** Copy IDs 1 through 10 into a new MergeTree table. Use a lightweight delete for even IDs. Show surviving IDs in ascending order.
