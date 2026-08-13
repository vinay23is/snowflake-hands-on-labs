# Final Review

Fifty review questions covering every lab in this repository. Use these to self-test after finishing all 18 labs, or to refresh your memory before an interview or a return to a project. Answers are intentionally concise — refer back to the relevant lab doc for full explanations.

## Architecture and Fundamentals

### 1. What is a virtual warehouse?

A named unit of compute that executes queries. It does not store data — storage and compute are billed and scaled independently in Snowflake.

### 2. Does suspending a warehouse delete data?

No. Suspending only stops compute (and clears that warehouse's local data cache). All table data remains in storage, completely unaffected.

### 3. Is a warehouse "inside" a database?

No. Warehouses (compute) and databases (storage organization) are separate, sibling hierarchies under the account — a warehouse is never nested inside a database.

### 4. What are Snowflake's three architectural layers?

Storage, Compute (virtual warehouses), and Cloud Services (query optimization, metadata, security, infrastructure management).

### 5. What is the difference between a database and a schema?

A database is a top-level container for schemas. A schema is a container for tables, views, stages, and other objects within a database. Table names only need to be unique within their schema.

### 6. What does a "fully qualified name" mean?

Referring to an object as `DATABASE.SCHEMA.OBJECT` rather than relying on the session's current context to resolve an unqualified name.

## Warehouses and Sizing

### 7. What's the difference between scaling up and scaling out a warehouse?

Scaling up (bigger size, e.g. Small → Medium) speeds up a single query by giving it more memory/compute. Scaling out (more clusters via `MAX_CLUSTER_COUNT`) handles more concurrent queries, not a faster single query.

### 8. What does `AUTO_SUSPEND` control?

How many seconds of inactivity before a warehouse automatically suspends itself, in order to stop billing when nothing is running.

### 9. What does "spilling to storage" in a query profile indicate?

The warehouse ran out of memory for an operation (commonly a sort, join, or window function) and had to write intermediate data to local or remote disk — both slower than in-memory processing, with remote spilling being worse. It's the clearest signal a warehouse is undersized for that query.

### 10. Why might an X-Large warehouse not run a query meaningfully faster than a Large warehouse?

Once a query's memory needs are already satisfied (no spilling), additional size mostly adds parallelism/throughput rather than fixing anything — returns diminish once spilling is eliminated.

## Caching

### 11. Name Snowflake's three caches.

Metadata cache (cloud services layer, no warehouse needed), warehouse/data cache (local disk on a running warehouse, cleared on suspend), and query result cache (cloud services layer, requires identical SQL text and equivalent role privileges).

### 12. What does `ALTER SESSION SET USE_CACHED_RESULT = FALSE` actually disable?

Only the query result cache. It does not disable the metadata cache or the warehouse data cache.

### 13. Does suspending a warehouse clear the query result cache?

No. The result cache lives above any individual warehouse (in the cloud services layer) and survives a warehouse being suspended or dropped.

### 14. If two different roles run the exact same query, can the second one hit the result cache from the first?

Yes, as long as the requesting role has equivalent access (e.g., `SELECT` privileges) on the underlying tables — result cache reuse depends on privilege equivalence, not on being the exact same role or session.

### 15. Does changing a column alias in a query affect result cache reuse?

Yes — the result cache requires byte-identical SQL text. Even a one-character alias change defeats it, though the warehouse data cache may still help if the underlying data was recently read.

## Database Objects

### 16. What are the three Snowflake table types, and how do they differ?

Permanent (full Time Travel and Fail-safe), transient (limited Time Travel, no Fail-safe, lower storage cost), and temporary (session-scoped, dropped automatically when the session ends, no Fail-safe).

### 17. Why does a temporary table disappear from `SHOW TABLES` in a different worksheet?

Temporary tables are session-scoped — they only exist within, and are only visible to, the session that created them.

### 18. What's the difference between `CREATE TABLE ... AS SELECT` and `CREATE TABLE ... LIKE`?

`AS SELECT` copies both structure and data from the source query. `LIKE` copies only column structure, producing an empty table.

### 19. What are the three view types, and what's the core trade-off of each?

Standard (query re-runs live, no extra storage), secure (definition hidden from users without base-table access, otherwise like standard), and materialized (result is precomputed and stored, faster reads, costs storage and background maintenance compute, requires Enterprise Edition+).

### 20. Why might `MODIFY COLUMN ... SET DATA TYPE` fail on a column with existing data?

Snowflake blocks a type change that would truncate or lose existing data — you'd need to drop and re-add the column instead, which discards the existing values.

## Querying

### 21. Why can `LIMIT` without `ORDER BY` return different rows on different runs?

With no explicit sort order, Snowflake is free to return any matching rows for the limit, and which micro-partitions it scans first (especially on larger tables) can vary between executions.

### 22. What's the difference between `WHERE` and `HAVING`?

`WHERE` filters rows before aggregation; `HAVING` filters after aggregation, and can reference aggregate expressions like `SUM(...)` that don't exist until grouping has occurred.

### 23. What's the difference between an inner `JOIN` and a `LEFT OUTER JOIN`?

An inner `JOIN` returns only rows matching in both tables. A `LEFT OUTER JOIN` returns every row from the left table, with `NULL`s filled in for right-table columns where no match exists.

### 24. What does `PIVOT`'s `FOR <column> IN (...)` clause control?

Which column's distinct values become new output columns in the pivoted result.

### 25. When should you use `IN` with a subquery instead of `=`?

When the subquery can return more than one row — `=` requires exactly one value, `IN` accepts a set.

## Query Profiling

### 26. What's the difference between `EXPLAIN` and the Query Profile?

`EXPLAIN` predicts a plan without executing the query (no compute cost). The Query Profile reports what actually happened after a query ran, including real timing and spilling metrics.

### 27. How does adding a `LIMIT` typically change a query's plan?

It can let Snowflake avoid fully sorting/processing the entire qualifying result set, since only enough rows to satisfy the limit are needed.

### 28. Where can you find a completed query's profile besides the worksheet's results pane?

Activity → Query History (formerly the History page), by clicking any past query's ID.

## Data Loading

### 29. What are the four stages of the load pipeline?

Local file → stage → file format → `COPY INTO` → table.

### 30. What's the difference between a table stage, a named internal stage, and an external stage?

A table stage (`@%table_name`) is automatically created per table. A named internal stage (`@stage_name`) exists independently, inside Snowflake-managed storage. An external stage points at your own registered cloud storage location (S3/Azure Blob/GCS).

### 31. Why might `ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE` be needed on a file format?

If every line in the source file ends with a trailing delimiter, that trailing delimiter is otherwise read as an extra, nonexistent column, and the load is rejected.

### 32. What SQL commands are used to unload data out of Snowflake into a stage?

`COPY INTO @stage FROM <table_or_query>`.

### 33. Are `GET` and `PUT` available in a plain Snowsight worksheet?

No — they require SnowSQL or another Snowflake driver/connector. Snowsight offers UI-based file upload/download to stages as a substitute for casual use.

## Semi-Structured Data

### 34. What Snowflake type holds arbitrary JSON?

`VARIANT`.

### 35. How do you access a nested field inside a `VARIANT` column?

Colon notation: `v:field.nested_field[array_index]`.

### 36. Why must a hyphenated JSON key be quoted in colon notation?

Without quotes, Snowflake parses the hyphen as subtraction rather than as part of an identifier — e.g., `v:air.dew-point` fails, `v:air."dew-point"` works.

### 37. Why does an extracted `VARIANT` string value display with surrounding double quotes?

Because it hasn't been cast to a native type (like `VARCHAR`) yet — the quotes are Snowflake's visual indicator that a value is still `VARIANT`.

### 38. What does `LATERAL FLATTEN` do?

Explodes an array (or object) into one row per element; columns from outside the array in the same source row repeat across every exploded row.

## Tasks

### 39. Which task in a task tree has a `SCHEDULE` clause?

Only the root task. Every other task in the tree uses `AFTER <parent_task_name>` to chain off its parent's completion.

### 40. Are newly created tasks running by default?

No — tasks are suspended by default and must be explicitly resumed (directly with `ALTER TASK ... RESUME`, or for a whole tree with `SYSTEM$TASK_DEPENDENTS_ENABLE`).

### 41. Does suspending a task delete it?

No. Suspending stops it from firing but the task object still exists as an account object until explicitly dropped with `DROP TASK`.

## Functions and Procedures

### 42. What's the core difference between a UDF and a stored procedure?

A UDF returns a value used inside a `SELECT` (or other expression context). A stored procedure is invoked with `CALL`, and can run multi-statement procedural logic, including dynamically built SQL.

### 43. In a JavaScript UDF, how is a parameter named `InputScale` referenced inside the JavaScript body?

As `INPUTSCALE` (uppercase) — Snowflake's SQL layer uppercases unquoted parameter names before handing them to the case-sensitive JavaScript runtime.

### 44. What does `EXECUTE AS OWNER` control on a stored procedure?

The procedure runs with the privileges of whoever owns it, not whoever calls it — useful for safely exposing a narrow privileged action to users who don't hold the underlying privilege directly.

### 45. What is `HLL()` used for, and what does it trade off?

An approximate distinct-count function (HyperLogLog), trading a small, bounded error (roughly 1–2%) for dramatically better performance than `COUNT(DISTINCT ...)` on very large tables.

## Security

### 46. Are privileges ever granted directly to a user in Snowflake?

No — privileges are granted to roles; roles are granted to users (and to other roles).

### 47. What's the difference between `GRANT ROLE x TO ROLE y` and `GRANT SELECT ON table TO ROLE x`?

The first creates role inheritance (`y` gains everything `x` can do). The second grants a specific privilege on a specific object to a role — no inheritance implied.

### 48. Why might a role with `SELECT` granted on a table still fail to query it?

It's also missing `USAGE` on the database and/or schema containing that table — reaching any object requires `USAGE` on every container above it, in addition to the object-level privilege.

### 49. Do custom role names create an inheritance hierarchy automatically (e.g., a role named "parent" and one named "child")?

No — role names carry no inherent meaning to Snowflake. Only an explicit `GRANT ROLE child TO ROLE parent` statement creates inheritance.

## Time Travel, Cloning, and Billing

### 50. Why is `CREATE TABLE x CLONE y` fast regardless of table size?

It doesn't copy any data up front — the clone initially points at the same underlying micro-partitions as the source, and Snowflake only tracks new storage as either table diverges afterward.
