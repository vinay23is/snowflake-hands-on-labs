# Lab 18 — Monitor Billing & Usage Information

## What This Lab Teaches

How to monitor what Snowflake is actually costing you: warehouse credit consumption, storage usage, session parameters, and account-wide activity views — both through Snowsight's UI and directly in SQL via `INFORMATION_SCHEMA` and `ACCOUNT_USAGE`.

> By the end of this lab, you should be able to query warehouse credit usage and storage usage over a date range, understand the difference between session-level and account-level parameters, and pull cost-relevant metrics (failed logins, busiest warehouses, longest queries) from `ACCOUNT_USAGE`.

## Concepts Before You Start

**What you're billed for.** Three broad categories: **compute** (virtual warehouse credits, billed per-second while running, minimum 60 seconds per resume), **storage** (bytes stored across active data, Time Travel, and Fail-safe, billed monthly), and **cloud services** (usually free up to 10% of your daily compute credit usage; only billed beyond that threshold, for the query optimization/metadata/security work the cloud services layer performs).

**`AUTO_SUSPEND` and `AUTO_RESUME` are your main cost levers on the compute side.** A warehouse with a short `AUTO_SUSPEND` (like the 300-second value used throughout this repository) stops billing quickly once queries stop arriving; `AUTO_RESUME = TRUE` means the next query automatically starts it again with no manual intervention — the combination gives you "pay only while actually working" behavior by default.

**Cost figures in this lab are illustrative, not current pricing.** Wherever this lab computes a dollar estimate, it uses example rates the original training material chose for teaching purposes (e.g., "assume $2.50 per credit"), not Snowflake's actual current pricing, which varies by edition, region, and contract. Check your own Snowflake account's rate sheet or your organization's contract for real figures.

## Objects Used in This Lab

```text
Role:      SYSADMIN (with a genuine ACCOUNTADMIN-only step — see below)
Warehouse: JAGUAR_WH
Database:  JAGUAR_DB
Reference: SNOWFLAKE.ACCOUNT_USAGE, INFORMATION_SCHEMA
```

## Environment Note — Where ACCOUNTADMIN Is Genuinely Required

The original lab explicitly states that some of its commands need `ACCOUNTADMIN` privilege, and that the classroom's `TRAINING_ROLE` was specially granted that access for the exercise. This is one of the few places in this repository where blanket-substituting `SYSADMIN` will not work out of the box.

By default, `SNOWFLAKE.ACCOUNT_USAGE` views and account-level billing pages in Snowsight are visible to `ACCOUNTADMIN` (and to the `SNOWFLAKE`-provided `GOVERNANCE_VIEWER`/`USAGE_VIEWER` roles on accounts where those exist), but **not** to `SYSADMIN` by default. You have two options:

1. **Run the `ACCOUNT_USAGE` steps as `ACCOUNTADMIN`** if your account gives you that role — the simplest path for a personal trial account, where you're likely the account owner already holding `ACCOUNTADMIN`.
2. **As `ACCOUNTADMIN`, grant read access to `SYSADMIN`** so you can stay on `SYSADMIN` for the rest of the lab:

```sql
USE ROLE ACCOUNTADMIN;
GRANT IMPORTED PRIVILEGES ON DATABASE SNOWFLAKE TO ROLE SYSADMIN;
```

This grant is why `ACCOUNTADMIN` is required here and nowhere else in this repository's blanket `SYSADMIN` substitution: reading account-wide billing/usage data is deliberately restricted to a small set of roles by default, and extending that access to another role is itself an account-administration action only `ACCOUNTADMIN` (or `SECURITYADMIN`, for the role-grant mechanics, though the specific `IMPORTED PRIVILEGES` grant here is an `ACCOUNTADMIN` action since it involves the `SNOWFLAKE` database) can perform. Do this once, and every `ACCOUNT_USAGE` query later in this lab (and in [Lab 11](11-lab-11-functions.md) and [Lab 17](17-lab-17-warehouse-sizing.md)) works from `SYSADMIN` going forward.

## Step 1 — Review Warehouse Usage in Snowsight

**Admin → Warehouses → JAGUAR_WH**: review the **Warehouse Load Over Time** chart. **Admin → Cost Management**: review credits billed for the period shown.

```sql
USE ROLE SYSADMIN;
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
USE WAREHOUSE JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;
USE SCHEMA JAGUAR_DB.PUBLIC;

SELECT *
FROM TABLE(INFORMATION_SCHEMA.WAREHOUSE_METERING_HISTORY(
    DATEADD('DAYS', -5, CURRENT_DATE())
));

SELECT warehouse_name, SUM(credits_used)
FROM TABLE(INFORMATION_SCHEMA.WAREHOUSE_METERING_HISTORY(
    DATEADD('DAYS', -5, CURRENT_DATE())
))
GROUP BY warehouse_name
ORDER BY SUM(credits_used) DESC;
```

## Step 2 — Billing & Usage in Snowsight

**Admin → Cost Management**: review total warehouses and credits billed for the current period, then drill into `JAGUAR_WH` specifically and expand/contract the time range to see the account-level summary update in response. Then toggle **Admin → Cost Management → Storage** (or the equivalent Average Storage Used view in your Snowsight version) between **Total**, **Database**, **Stage**, and **Fail-safe** categories.

```sql
SELECT * FROM TABLE(INFORMATION_SCHEMA.WAREHOUSE_METERING_HISTORY(
    DATEADD('DAYS', -7, CURRENT_DATE())
));
```

## Step 3 — Session Parameters

```sql
SHOW PARAMETERS IN SESSION;

SHOW PARAMETERS LIKE 'DATE_OUTPUT_FORMAT' IN SESSION;

SELECT CURRENT_DATE();

ALTER SESSION SET DATE_OUTPUT_FORMAT = 'DD MON YYYY';

SELECT CURRENT_DATE();
```

**Expected result:** the date format visibly changes after the `ALTER SESSION`.

Open a **new** worksheet (a new session) and run `SELECT CURRENT_DATE();` there too. **Expected result:** it prints in Snowflake's default `YYYY-MM-DD` format, not the `DD MON YYYY` format you just set — because `ALTER SESSION` is scoped to exactly one session, and a new worksheet is a new, independent session. This is the same session-scoping concept from temporary tables in [Lab 06](06-lab-06-database-objects.md), applied to parameters instead of objects.

## Step 4 — Monitor Storage (Requires the ACCOUNT_USAGE Access from the Environment Note)

```sql
SELECT *
FROM TABLE(INFORMATION_SCHEMA.DATABASE_STORAGE_USAGE_HISTORY(
    DATEADD('days', -5, CURRENT_DATE()), CURRENT_DATE()
));

SELECT
    usage_date,
    SUM(average_database_bytes) AS average_database_bytes,
    SUM(average_failsafe_bytes) AS average_failsafe_bytes
FROM TABLE(INFORMATION_SCHEMA.DATABASE_STORAGE_USAGE_HISTORY(
    DATEADD('days', -5, CURRENT_DATE()), CURRENT_DATE()
))
GROUP BY usage_date
ORDER BY usage_date;

SELECT *
FROM TABLE(INFORMATION_SCHEMA.STAGE_STORAGE_USAGE_HISTORY(
    DATEADD(DAYS, -5, CURRENT_DATE()), CURRENT_DATE()
));

SELECT *
FROM SNOWFLAKE.ACCOUNT_USAGE.STORAGE_USAGE
WHERE usage_date >= DATEADD('DAYS', -7, CURRENT_DATE())
ORDER BY usage_date;
```

```sql
-- Replace YYYY-MM-DD with an actual date you want to inspect.
SELECT *
FROM TABLE(INFORMATION_SCHEMA.STAGE_STORAGE_USAGE_HISTORY(
    DATE_RANGE_START => 'YYYY-MM-DD'
));
```

## Step 5 — Query Views in Information Schema

```sql
SELECT *
FROM TABLE(INFORMATION_SCHEMA.WAREHOUSE_METERING_HISTORY(
    DATE_RANGE_START => DATE_TRUNC(MONTH, CURRENT_DATE),
    DATE_RANGE_END => DATEADD(MONTH, 1, DATE_TRUNC(MONTH, CURRENT_DATE)),
    WAREHOUSE_NAME => 'JAGUAR_WH'
))
ORDER BY start_time;

SELECT *
FROM TABLE(INFORMATION_SCHEMA.DATABASE_STORAGE_USAGE_HISTORY(
    DATEADD('days', -3, CURRENT_DATE()), CURRENT_DATE(), 'JAGUAR_DB'
));

SELECT *
FROM SNOWFLAKE_SAMPLE_DATA.INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA = 'WEATHER'
ORDER BY bytes DESC;
```

**Note:** this last query looks for a `WEATHER` schema inside `SNOWFLAKE_SAMPLE_DATA` — it exists in the original lab's `TRAINING_DB`, not in the built-in sample database. Run it against your own `JAGUAR_DB` instead to see real results:

```sql
SELECT *
FROM JAGUAR_DB.INFORMATION_SCHEMA.TABLES
ORDER BY bytes DESC NULLS LAST;
```

```sql
SELECT DISTINCT
    r.grantee,
    r.role_name,
    r.role_owner,
    d.database_name,
    d.database_owner
FROM INFORMATION_SCHEMA.APPLICABLE_ROLES r
JOIN INFORMATION_SCHEMA.DATABASES d ON d.database_owner = r.role_name
WHERE r.grantee = '<your_username>';
```

## Step 6 — Query Views in Account Usage

```sql
SELECT user_name,
    SUM(IFF(is_success = 'NO', 1, 0)) AS failed_logins,
    COUNT(*) AS logins,
    SUM(IFF(is_success = 'NO', 1, 0)) / NULLIF(COUNT(*), 0) AS login_failure_rate
FROM SNOWFLAKE.ACCOUNT_USAGE.LOGIN_HISTORY
WHERE event_timestamp > DATE_TRUNC(MONTH, CURRENT_DATE)
GROUP BY 1
ORDER BY 4 DESC;

SELECT warehouse_name, COUNT(*) AS number_of_jobs
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE start_time >= DATE_TRUNC(MONTH, CURRENT_DATE)
AND warehouse_name IS NOT NULL
GROUP BY 1 ORDER BY 2 DESC;
```

```sql
-- Example/teaching rate only — not current Snowflake pricing.
SET compute_price = 2.50;

SELECT DATE_TRUNC(DAY, start_time) AS usage_day,
    SUM(COALESCE(credits_used, 0.00)) AS total_credits,
    SUM($compute_price * COALESCE(credits_used, 0.00)) AS billable_warehouse_usage
FROM SNOWFLAKE.ACCOUNT_USAGE.WAREHOUSE_METERING_HISTORY
WHERE start_time >= DATE_TRUNC(DAY, DATEADD(DAY, -3, CURRENT_TIMESTAMP))
AND start_time < DATE_TRUNC(DAY, CURRENT_TIMESTAMP)
GROUP BY 1;
```

```sql
-- Example/teaching rate only — not current Snowflake pricing.
SET storage_price = 23;

SELECT DATE_TRUNC(DAY, usage_date) AS usage_day,
    ROUND(AVG(storage_bytes) / POWER(1024, 4), 3) AS billable_database_tb,
    ROUND(AVG(failsafe_bytes) / POWER(1024, 4), 3) AS billable_failsafe_tb,
    ROUND(AVG(stage_bytes) / POWER(1024, 4), 3) AS billable_stage_tb,
    $storage_price * (billable_database_tb + billable_failsafe_tb + billable_stage_tb) AS total_billable_storage_usd
FROM SNOWFLAKE.ACCOUNT_USAGE.STORAGE_USAGE
WHERE usage_date >= DATE_TRUNC(DAY, DATEADD(DAY, -3, CURRENT_TIMESTAMP))
AND usage_date < DATE_TRUNC(DAY, CURRENT_TIMESTAMP)
GROUP BY 1;
```

```sql
SELECT query_text, user_name, role_name,
    database_name, warehouse_name, warehouse_size, execution_status,
    ROUND(total_elapsed_time / 1000, 3) AS elapsed_sec
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
ORDER BY total_elapsed_time DESC LIMIT 10;

SELECT user_name, ROUND(SUM(total_elapsed_time) / 1000 / 60 / 60, 3) AS elapsed_hrs
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE start_time >= DATE_TRUNC(DAY, DATEADD(DAY, -5, CURRENT_TIMESTAMP))
AND start_time < DATE_TRUNC(DAY, CURRENT_TIMESTAMP)
GROUP BY 1 ORDER BY 2 DESC
LIMIT 10;
```

## Step 7 — Cleanup

```sql
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

## Common Errors and Fixes

### `SQL access control error: Insufficient privileges to operate on database 'SNOWFLAKE'`

You're querying `ACCOUNT_USAGE` from a role that hasn't been granted access. Run `GRANT IMPORTED PRIVILEGES ON DATABASE SNOWFLAKE TO ROLE SYSADMIN;` as `ACCOUNTADMIN` (see the Environment Note), or switch to `ACCOUNTADMIN` for just these queries.

### `ACCOUNT_USAGE` results seem incomplete or empty for very recent activity

Expected — `ACCOUNT_USAGE` views have data latency ranging from under an hour to several hours depending on the specific view; `LOGIN_HISTORY` and `QUERY_HISTORY` are both subject to this. Use the `INFORMATION_SCHEMA` equivalents (Step 5) for lower-latency, shorter-retention results.

### `Division by zero` on the login failure rate query

The `NULLIF(COUNT(*), 0)` guard in that query exists specifically to prevent this — if you modify the query and remove it, a user with zero total logins in the window would cause a divide-by-zero. Keep the `NULLIF` guard, or add an equivalent one, in any variant you write yourself.

### Dollar figures from the cost-estimate queries don't match your actual bill

Expected — `$2.50`/credit and `$23`/TB/month in Step 6 are the original training material's example rates for teaching the calculation shape, not real Snowflake pricing. Substitute your account's actual contracted rate (visible in Snowsight's Cost Management pages, or your Snowflake order form) if you want a query that reflects real spend.

## Why This Matters in the Real World

Every metric queried in this lab — credit consumption by warehouse, storage growth by category, longest-running queries, failed login attempts — is exactly what a real FinOps or platform-engineering function inside a company builds dashboards and alerts on top of. Understanding the genuine `ACCOUNTADMIN`/`IMPORTED PRIVILEGES` requirement here (rather than papering over it) matters because in a real organization, extending billing visibility to more roles is a deliberate governance decision, not something to route around.

## Lab Completion Checklist

- [ ] Reviewed warehouse load and billing in Snowsight's Cost Management pages
- [ ] Queried `WAREHOUSE_METERING_HISTORY` via `INFORMATION_SCHEMA`
- [ ] Observed session-scoped parameter behavior (`DATE_OUTPUT_FORMAT`) across two worksheets
- [ ] `ACCOUNT_USAGE` access confirmed or granted from `ACCOUNTADMIN` to `SYSADMIN`
- [ ] Storage usage queried via `INFORMATION_SCHEMA` and `ACCOUNT_USAGE`
- [ ] Failed-login and busiest-warehouse queries run against `ACCOUNT_USAGE`
- [ ] Example cost-estimate queries run, with pricing understood as illustrative only
- [ ] Warehouse suspended

## What You Should Remember

- Compute, storage, and (above a threshold) cloud services are the three billed categories in Snowflake.
- `ACCOUNT_USAGE` visibility is restricted by default to `ACCOUNTADMIN`-adjacent roles — extending it to `SYSADMIN` requires an explicit `GRANT IMPORTED PRIVILEGES ON DATABASE SNOWFLAKE`, itself an `ACCOUNTADMIN` action.
- `ALTER SESSION SET <parameter>` only affects the current session, not other worksheets or future sessions.
- `INFORMATION_SCHEMA` usage/history views have lower latency and shorter retention than their `ACCOUNT_USAGE` counterparts.
- Any dollar-cost query using a hardcoded rate is only as accurate as that rate — substitute your account's actual pricing for real numbers.
