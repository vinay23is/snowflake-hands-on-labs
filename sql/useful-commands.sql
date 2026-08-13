-- =========================================================
-- Useful Commands
-- Reusable reference SQL, paired with docs/snowflake-cheat-sheet.md.
-- Not tied to any single lab — copy individual blocks as needed.
-- =========================================================

-- ---------------------------------------------------------
-- Session context
-- ---------------------------------------------------------
SELECT
    CURRENT_USER(),
    CURRENT_ROLE(),
    CURRENT_WAREHOUSE(),
    CURRENT_DATABASE(),
    CURRENT_SCHEMA();

SHOW WAREHOUSES;
SHOW DATABASES;
SHOW SCHEMAS;
SHOW TABLES;
SHOW VIEWS;
SHOW STAGES;
SHOW FILE FORMATS;
SHOW TASKS;
SHOW ROLES;
SHOW PARAMETERS IN SESSION;

-- ---------------------------------------------------------
-- Warehouse lifecycle
-- ---------------------------------------------------------
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH
    WAREHOUSE_SIZE = XSmall
    INITIALLY_SUSPENDED = TRUE
    AUTO_SUSPEND = 300
    AUTO_RESUME = TRUE;

ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = Medium;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH RESUME;

-- ---------------------------------------------------------
-- Caching controls
-- ---------------------------------------------------------
ALTER SESSION SET USE_CACHED_RESULT = FALSE;  -- disable result cache only
ALTER SESSION SET USE_CACHED_RESULT = TRUE;

-- ---------------------------------------------------------
-- Object history / undrop
-- ---------------------------------------------------------
SHOW TABLES HISTORY;
-- UNDROP TABLE <name>;

-- ---------------------------------------------------------
-- Time Travel lookups
-- ---------------------------------------------------------
-- SELECT * FROM <table> AT (TIMESTAMP => '2024-01-01 00:00:00'::TIMESTAMP);
-- SELECT * FROM <table> BEFORE (STATEMENT => '<query_id>');
-- SELECT * FROM <table> AT (OFFSET => -3600);

-- ---------------------------------------------------------
-- Query diagnostics
-- ---------------------------------------------------------
SELECT * FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));

SELECT * FROM TABLE(INFORMATION_SCHEMA.QUERY_HISTORY(
    DATEADD('hours', -1, CURRENT_TIMESTAMP()), CURRENT_TIMESTAMP()
))
ORDER BY start_time DESC;

-- ---------------------------------------------------------
-- Storage and credit usage (see docs/18-lab-18-billing-and-usage.md
-- for the ACCOUNT_USAGE access prerequisite)
-- ---------------------------------------------------------
SELECT *
FROM TABLE(INFORMATION_SCHEMA.WAREHOUSE_METERING_HISTORY(
    DATEADD('DAYS', -7, CURRENT_DATE())
));

SELECT *
FROM TABLE(INFORMATION_SCHEMA.DATABASE_STORAGE_USAGE_HISTORY(
    DATEADD('days', -7, CURRENT_DATE()), CURRENT_DATE()
));

SELECT warehouse_name, COUNT(*) AS number_of_jobs
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE start_time >= DATE_TRUNC(MONTH, CURRENT_DATE)
AND warehouse_name IS NOT NULL
GROUP BY 1 ORDER BY 2 DESC;

-- ---------------------------------------------------------
-- Access control checks
-- ---------------------------------------------------------
SHOW GRANTS TO ROLE SYSADMIN;
-- SHOW GRANTS TO USER <username>;
-- SHOW GRANTS ON TABLE <db.schema.table>;
