SELECT number AS id, number % 4 AS tenant, 1704067200 + number AS epoch,
       if(number % 5 = 0, '/api/ERROR', '/api/ok') AS path, number % 100 AS ms
FROM numbers(60000) INTO OUTFILE 'ccd_events.parquet' FORMAT Parquet;
