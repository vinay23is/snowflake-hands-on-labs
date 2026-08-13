# Lab 11 — Snowflake Functions

## What This Lab Teaches

A tour of Snowflake's built-in function library across four categories: scalar functions (operate row by row), window/aggregate functions (operate across a group of rows), table functions (return a set of rows, used in a `FROM` clause), and system functions (return metadata/diagnostic information about your account).

> By the end of this lab, you should be able to distinguish a scalar function from a table function by how it's called, use `CASE` and `IFF` for conditional logic, use window functions with `OVER (PARTITION BY ... ORDER BY ...)`, and query Snowflake's own account activity through `ACCOUNT_USAGE` and table functions like `RESULT_SCAN`.

## Concepts Before You Start

**Scalar vs. table functions.** A scalar function (`UPPER`, `IFF`, `DATE_PART`) takes zero or more values and returns exactly one value per row — it appears anywhere an expression can go. A table function (`FLATTEN`, `RESULT_SCAN`, `QUERY_HISTORY`) returns a *set of rows*, and can only be used inside a `FROM` clause, typically wrapped in `TABLE(...)`.

**Window functions.** An aggregate function like `SUM` normally collapses many rows into one via `GROUP BY`. Adding `OVER (PARTITION BY ... ORDER BY ...)` turns it into a **window function** instead: it still computes an aggregate, but keeps every original row and adds the aggregate as a new column computed over a "window" of related rows (the partition), rather than collapsing them together.

**`ACCOUNT_USAGE` vs. `INFORMATION_SCHEMA`.** Both expose metadata about your account's activity, but `ACCOUNT_USAGE` (under the `SNOWFLAKE` database) has broader history retention and typically needs the querying role to have visibility into account-level activity, while `INFORMATION_SCHEMA` is scoped per-database and has a shorter retention window with less delay. You'll use `ACCOUNT_USAGE.QUERY_HISTORY` and `INFORMATION_SCHEMA.QUERY_HISTORY` both in this lab to see the difference in practice.

## Objects Used in This Lab

```text
Role:      SYSADMIN
Warehouse: JAGUAR_WH
Database:  JAGUAR_DB
Reference: SNOWFLAKE_SAMPLE_DATA.TPCH_SF1, SNOWFLAKE.ACCOUNT_USAGE
```

## Step 1 — Scalar Functions

```sql
USE ROLE SYSADMIN;
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
USE WAREHOUSE JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;
USE SCHEMA JAGUAR_DB.PUBLIC;

ALTER SESSION SET USE_CACHED_RESULT = FALSE;

SELECT c_name, UPPER(c_name)
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.CUSTOMER;
```

```sql
SELECT
    o_orderkey,
    o_totalprice,
    o_orderpriority,
    IFF(o_orderpriority LIKE '1-URGENT', o_totalprice * 0.01, o_totalprice * 0.005)::NUMBER(16,2) AS ShippingCost
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS;
```

`IFF(condition, value_if_true, value_if_false)` is Snowflake's shorthand for a two-branch `CASE` — this computes a higher shipping cost percentage for urgent orders.

```sql
SELECT (c_salutation || ' ' || c_first_name || ' ' || c_last_name) AS full_name,
    CASE
        WHEN c_preferred_cust_flag LIKE 'Y' THEN 'Preferred Customer'
        WHEN c_preferred_cust_flag LIKE 'N' THEN 'Not Preferred Customer'
    END AS customer_status
FROM SNOWFLAKE_SAMPLE_DATA.TPCDS_SF100TCL.CUSTOMER
LIMIT 100;
```

Note this query has no `ELSE` branch — any row where `c_preferred_cust_flag` is `NULL` (neither `'Y'` nor `'N'`) will get a `NULL` `customer_status` rather than an error. That's a valid, common pattern, but worth doing deliberately rather than by accident — add an `ELSE 'Unknown'` if you want to make missing data explicit instead of silent.

```sql
SELECT RANDOM() AS random_variable;

SELECT RANDOM(100) AS random_fixed;
```

`RANDOM()` with no argument returns a different value every call. `RANDOM(<seed>)` with a fixed seed returns the same value every time that exact call is evaluated within a statement (you saw this in [Lab 07](07-lab-07-query-fundamentals.md)'s `CASE` exercise).

```sql
SELECT CURRENT_DATE(), DATE_PART('DAY', CURRENT_DATE()), CURRENT_TIME();
```

## Step 2 — String Functions with Account Activity

```sql
SELECT STRTOK_TO_ARRAY(query_text)
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE query_text LIKE 'select%'
AND query_text NOT LIKE 'select 1%'
LIMIT 5;

SELECT STRTOK_TO_ARRAY(query_text),
    ARRAY_TO_STRING(STRTOK_TO_ARRAY(query_text), '#')
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE query_text LIKE 'select%'
AND query_text NOT LIKE 'select 1%'
LIMIT 5;
```

`STRTOK_TO_ARRAY` tokenizes a string (by default splitting on whitespace) into an array; `ARRAY_TO_STRING` reverses that with a chosen separator. These two together illustrate that Snowflake `ARRAY` values are first-class — you can build them from a string, and rebuild a string from them.

**Note:** `ACCOUNT_USAGE` views have retention windows and a data latency (up to 45 minutes to 3 hours depending on the view) — if your account is brand new, `QUERY_HISTORY` may have very few rows yet, and results will only reflect queries that happened at least several minutes ago, not the query you just ran.

## Step 3 — Aggregate Window Functions

```sql
SELECT DAYOFMONTH(start_time), start_time, end_time, warehouse_name, credits_used,
    SUM(credits_used) OVER (
        PARTITION BY DAYOFMONTH(start_time), warehouse_name
        ORDER BY DAYOFMONTH(start_time), warehouse_name
    ) AS day_tot_credits
FROM SNOWFLAKE.ACCOUNT_USAGE.WAREHOUSE_METERING_HISTORY
ORDER BY warehouse_name;
```

`PARTITION BY` divides the rows into groups (here: same day-of-month and same warehouse); `SUM(...) OVER (...)` computes the running/grouped total *without* collapsing rows the way a plain `GROUP BY` would — every original row survives, each annotated with its group's total.

```sql
SELECT MONTH(qh.start_time) AS "month", DAYOFMONTH(qh.start_time) AS dom,
    qh.warehouse_name,
    AVG(qh.total_elapsed_time),
    MIN(qh.total_elapsed_time),
    MAX(qh.total_elapsed_time),
    STDDEV(qh.total_elapsed_time)
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY qh
WHERE query_text LIKE 'select%'
AND query_text NOT LIKE 'select 1%'
GROUP BY "month", dom, qh.warehouse_name
ORDER BY "month", dom, qh.warehouse_name;
```

This one *is* a normal `GROUP BY` aggregation (no `OVER`), included for comparison — same underlying statistics vocabulary (`AVG`, `MIN`, `MAX`, `STDDEV`), just collapsing rows instead of annotating them.

## Step 4 — Table and System Functions

```sql
SELECT * FROM TABLE(INFORMATION_SCHEMA.QUERY_HISTORY(
    DATEADD('hours', -1, CURRENT_TIMESTAMP()), CURRENT_TIMESTAMP()
))
ORDER BY start_time;
```

```sql
SELECT * FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));
```

`RESULT_SCAN` re-reads the result set of a previous query (by its query ID) as if it were a table — no need to re-run the original query. `LAST_QUERY_ID()` conveniently refers to whichever query you just ran in this session.

```sql
SHOW TABLES;
SELECT CONCAT('DESC ', "name", ';')
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));
```

This pattern — `SHOW` something, then `RESULT_SCAN` its output to generate more SQL statements from it — is a common trick for bulk-generating repetitive DDL/DML (e.g., a `DESCRIBE` for every table returned by `SHOW TABLES`). Note that `"name"` is quoted in lowercase here: Snowflake's SQL is case-insensitive and folds unquoted identifiers to uppercase, but the `name` column in `SHOW` command output is actually lowercase, so referencing it without quotes (`name`) would fail to match; quoting it exactly as `"name"` is required.

```sql
SELECT SYSTEM$WHITELIST();
```

## Important Lab Correction

### Original Lab

The lab calls `SYSTEM$WHITELIST()` to list hosts Snowflake needs unblocked on your network for connectivity.

### Recommended Approach

Use `SYSTEM$ALLOWLIST()` instead:

```sql
SELECT SYSTEM$ALLOWLIST();
```

### Why

`SYSTEM$WHITELIST` is a deprecated function name. Snowflake renamed it to `SYSTEM$ALLOWLIST` as part of a broader industry move away from "whitelist/blacklist" terminology; the old name may still work in some accounts for backward compatibility, but new work should use the current name, and it may be removed entirely in the future.

```sql
SELECT VALUE:type AS type,
    VALUE:host AS host,
    VALUE:port AS port
FROM TABLE(FLATTEN(INPUT => PARSE_JSON(SYSTEM$ALLOWLIST())));
```

`SYSTEM$ALLOWLIST()` returns a single JSON array as a `VARIANT`; `PARSE_JSON` isn't even required here since the function already returns `VARIANT`, but is harmless if included defensively. `FLATTEN` explodes that array into one row per element, and the `VALUE:type`/`VALUE:host`/`VALUE:port` colon-notation extracts fields from each element — a preview of the semi-structured data techniques covered fully in [Lab 15](15-lab-15-semi-structured-json.md).

## Step 5 — Cleanup

```sql
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

## Common Errors and Fixes

### `Function SYSTEM$WHITELIST not found` (or a deprecation warning)

Use `SYSTEM$ALLOWLIST()` — see the Lab Correction above.

### `SQL compilation error: invalid identifier 'NAME'`

You quoted `"name"` inconsistently, or ran the `CONCAT` query without first running `SHOW TABLES` in the *same session* — `RESULT_SCAN(LAST_QUERY_ID())` only works against the most recent query in your current session, so the `SHOW TABLES` has to run immediately before it.

### `ACCOUNT_USAGE` queries return zero or very few rows

Expected on a new account, or if you ran the query too soon after generating activity — `ACCOUNT_USAGE` views have a data latency of up to a few hours depending on the view. This is not an error; try `INFORMATION_SCHEMA` table functions instead for lower-latency (but shorter-retention) results.

## Why This Matters in the Real World

Window functions are everywhere in analytics SQL — running totals, rankings, period-over-period comparisons — and knowing when to reach for `OVER (PARTITION BY ...)` instead of `GROUP BY` is a core analytical SQL skill. Querying `ACCOUNT_USAGE`/`INFORMATION_SCHEMA` yourself, rather than only using the Snowsight UI, is exactly how teams build custom cost dashboards, alerting, and audit tooling on top of Snowflake's own operational data.

## Lab Completion Checklist

- [ ] Scalar functions (`UPPER`, `IFF`, `CASE`, `RANDOM`, date functions) exercised
- [ ] String tokenization functions run against real query history
- [ ] Window function (`SUM ... OVER (PARTITION BY ...)`) run and compared to a plain `GROUP BY`
- [ ] Table functions (`INFORMATION_SCHEMA.QUERY_HISTORY`, `RESULT_SCAN`) used
- [ ] `SYSTEM$ALLOWLIST()` used in place of deprecated `SYSTEM$WHITELIST()`
- [ ] `FLATTEN` used to explode a JSON array result
- [ ] Warehouse resized to XSmall and suspended

## What You Should Remember

- Scalar functions return one value per row; table functions return a row set and belong in `FROM TABLE(...)`.
- `OVER (PARTITION BY ...)` keeps every row while adding a group-level aggregate; `GROUP BY` collapses rows.
- `SYSTEM$WHITELIST` is deprecated — use `SYSTEM$ALLOWLIST`.
- `ACCOUNT_USAGE` has broader retention but higher latency than `INFORMATION_SCHEMA`.
- `RESULT_SCAN(LAST_QUERY_ID())` re-reads your previous query's result without re-running it.
