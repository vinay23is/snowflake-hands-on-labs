-- =========================================================
-- Lab 18 - Monitor Billing & Usage Information
-- See docs/18-lab-18-billing-and-usage.md for full explanations.
-- NOTE: ACCOUNT_USAGE queries require ACCOUNTADMIN, or a role granted
-- IMPORTED PRIVILEGES on the SNOWFLAKE database (see Environment Note).
-- =========================================================

-- One-time setup (run as ACCOUNTADMIN) so SYSADMIN can query ACCOUNT_USAGE
-- for the rest of this lab and for Labs 11 and 17:
-- USE ROLE ACCOUNTADMIN;
-- GRANT IMPORTED PRIVILEGES ON DATABASE SNOWFLAKE TO ROLE SYSADMIN;

USE ROLE SYSADMIN;
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
USE WAREHOUSE JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;
USE SCHEMA JAGUAR_DB.PUBLIC;

-- ---------------------------------------------------------
-- Step 1: Warehouse usage
-- ---------------------------------------------------------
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

-- ---------------------------------------------------------
-- Step 2: Rolling 7-day warehouse usage
-- ---------------------------------------------------------
SELECT * FROM TABLE(INFORMATION_SCHEMA.WAREHOUSE_METERING_HISTORY(
    DATEADD('DAYS', -7, CURRENT_DATE())
));

-- ---------------------------------------------------------
-- Step 3: Session parameters
-- ---------------------------------------------------------
SHOW PARAMETERS IN SESSION;

SHOW PARAMETERS LIKE 'DATE_OUTPUT_FORMAT' IN SESSION;

SELECT CURRENT_DATE();

ALTER SESSION SET DATE_OUTPUT_FORMAT = 'DD MON YYYY';

SELECT CURRENT_DATE();

-- Open a NEW worksheet and run SELECT CURRENT_DATE(); there — expect the
-- default YYYY-MM-DD format, since ALTER SESSION only affects this session.

-- ---------------------------------------------------------
-- Step 4: Storage monitoring
-- ---------------------------------------------------------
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

-- Replace YYYY-MM-DD with an actual date.
-- SELECT *
-- FROM TABLE(INFORMATION_SCHEMA.STAGE_STORAGE_USAGE_HISTORY(
--     DATE_RANGE_START => 'YYYY-MM-DD'
-- ));

-- ---------------------------------------------------------
-- Step 5: Information Schema views
-- ---------------------------------------------------------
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

-- Original lab queried TRAINING_DB's WEATHER schema (classroom-only);
-- substituted with JAGUAR_DB below.
SELECT *
FROM JAGUAR_DB.INFORMATION_SCHEMA.TABLES
ORDER BY bytes DESC NULLS LAST;

-- Replace <your_username> with your actual login name.
SELECT DISTINCT
    r.grantee,
    r.role_name,
    r.role_owner,
    d.database_name,
    d.database_owner
FROM INFORMATION_SCHEMA.APPLICABLE_ROLES r
JOIN INFORMATION_SCHEMA.DATABASES d ON d.database_owner = r.role_name
WHERE r.grantee = '<your_username>';

-- ---------------------------------------------------------
-- Step 6: Account Usage views
-- ---------------------------------------------------------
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

-- Example/teaching rate only -- NOT current Snowflake pricing.
SET compute_price = 2.50;

SELECT DATE_TRUNC(DAY, start_time) AS usage_day,
    SUM(COALESCE(credits_used, 0.00)) AS total_credits,
    SUM($compute_price * COALESCE(credits_used, 0.00)) AS billable_warehouse_usage
FROM SNOWFLAKE.ACCOUNT_USAGE.WAREHOUSE_METERING_HISTORY
WHERE start_time >= DATE_TRUNC(DAY, DATEADD(DAY, -3, CURRENT_TIMESTAMP))
AND start_time < DATE_TRUNC(DAY, CURRENT_TIMESTAMP)
GROUP BY 1;

-- Example/teaching rate only -- NOT current Snowflake pricing.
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

-- ---------------------------------------------------------
-- Step 7: Cleanup
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
