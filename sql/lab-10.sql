-- =========================================================
-- Lab 10 - Introduction to Tasks
-- See docs/10-lab-10-tasks.md for full explanations.
-- =========================================================

-- ---------------------------------------------------------
-- Step 1: Context
-- ---------------------------------------------------------
USE ROLE SYSADMIN;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
USE WAREHOUSE JAGUAR_WH;
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = xsmall;
USE DATABASE JAGUAR_DB;
CREATE SCHEMA IF NOT EXISTS JAGUAR_TASKS_SCHEMA;
USE SCHEMA JAGUAR_TASKS_SCHEMA;

-- ---------------------------------------------------------
-- Step 2: Tables
-- ---------------------------------------------------------
CREATE OR REPLACE TABLE AVG_SHIPPING_IN_DAYS (
    yr INTEGER, mon INTEGER, avg_shipping_days DECIMAL(18,2)
);

CREATE OR REPLACE TABLE SHIPPING_BY_DATE (
    orderdate DATE, shipdate DATE, daystoship DECIMAL(18,2)
);

CREATE OR REPLACE TABLE year_month (
    id INTEGER AUTOINCREMENT(1,1), yr INTEGER, mon INTEGER
);

INSERT INTO year_month(yr, mon) VALUES (1992, 1);

SELECT * FROM year_month;

-- ---------------------------------------------------------
-- Step 3: Task tree
-- Original lab read from TRAINING_DB.TPCH_SF1 (classroom-only);
-- substituted with SNOWFLAKE_SAMPLE_DATA.TPCH_SF1 below.
-- ---------------------------------------------------------
CREATE OR REPLACE TASK insert_shipping_by_date_rows
    WAREHOUSE = 'JAGUAR_WH'
    SCHEDULE = 'USING CRON 0-59 0-23 * * * America/Chicago'
AS
    INSERT INTO JAGUAR_DB.JAGUAR_TASKS_SCHEMA.SHIPPING_BY_DATE (ORDERDATE, SHIPDATE, DAYSTOSHIP)
    SELECT
        O_ORDERDATE,
        L_SHIPDATE,
        L_SHIPDATE - O_ORDERDATE AS FULFILL_DATE
    FROM
        SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS O
        LEFT JOIN SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.LINEITEM L ON O.O_ORDERKEY = L.L_ORDERKEY
    WHERE
        YEAR(O_ORDERDATE) = (SELECT yr FROM JAGUAR_DB.JAGUAR_TASKS_SCHEMA.year_month WHERE ID = (SELECT MAX(ID) FROM year_month))
        AND
        MONTH(O_ORDERDATE) = (SELECT mon FROM JAGUAR_DB.JAGUAR_TASKS_SCHEMA.year_month WHERE ID = (SELECT MAX(ID) FROM year_month));

CREATE OR REPLACE TASK average_monthly_shipping
    WAREHOUSE = 'JAGUAR_WH'
    AFTER insert_shipping_by_date_rows
AS
    INSERT INTO JAGUAR_DB.JAGUAR_TASKS_SCHEMA.AVG_SHIPPING_IN_DAYS(yr, mon, avg_shipping_days)
    SELECT
        YEAR(orderdate) AS yr,
        MONTH(orderdate) AS mon,
        AVG(daystoship) AS avg_shipping_days
    FROM
        JAGUAR_DB.JAGUAR_TASKS_SCHEMA.SHIPPING_BY_DATE
    WHERE
        yr = (SELECT yr FROM JAGUAR_DB.JAGUAR_TASKS_SCHEMA.year_month WHERE ID = (SELECT MAX(ID) FROM year_month))
        AND
        mon = (SELECT mon FROM JAGUAR_DB.JAGUAR_TASKS_SCHEMA.year_month WHERE ID = (SELECT MAX(ID) FROM year_month))
    GROUP BY
        YEAR(orderdate), MONTH(orderdate);

CREATE OR REPLACE TASK increment_year_month
    WAREHOUSE = 'JAGUAR_WH'
    AFTER average_monthly_shipping
AS
    INSERT INTO year_month (yr, mon)
    SELECT DISTINCT
        IFF(mon = 12, yr + 1, yr) AS YR,
        IFF(mon = 12, 1, mon + 1) AS MON
    FROM year_month
    WHERE ID = (SELECT MAX(ID) FROM year_month);

CREATE OR REPLACE PROCEDURE stop_tasks()
    RETURNS string
    LANGUAGE javascript
    STRICT
AS
$$
    var r = 'continue';
    var mon = snowflake.createStatement({sqlText: 'SELECT mon FROM JAGUAR_DB.JAGUAR_TASKS_SCHEMA.year_month WHERE ID = (SELECT MAX(ID) FROM year_month);'});

    var result = mon.execute();
    result.next();
    var x = result.getColumnValue(1);

    if (x >= 11) {
        var killstmt1 = snowflake.createStatement({sqlText: 'ALTER TASK insert_shipping_by_date_rows SUSPEND;'});
        var killstmt2 = snowflake.createStatement({sqlText: 'ALTER TASK average_monthly_shipping SUSPEND;'});
        var killstmt3 = snowflake.createStatement({sqlText: 'ALTER TASK increment_year_month SUSPEND;'});

        killstmt1.execute();
        killstmt2.execute();
        killstmt3.execute();

        r = 'stopped';
    }
    return r;
$$;

CREATE OR REPLACE TASK stop_tasks
    WAREHOUSE = 'JAGUAR_WH'
    AFTER increment_year_month
AS
    CALL stop_tasks();

-- ---------------------------------------------------------
-- Step 4: Start the tree
-- ---------------------------------------------------------
SELECT SYSTEM$TASK_DEPENDENTS_ENABLE('insert_shipping_by_date_rows');

-- ---------------------------------------------------------
-- Step 5: Monitor (re-run every minute or two)
-- ---------------------------------------------------------
SELECT * FROM year_month;
SELECT * FROM SHIPPING_BY_DATE;
SELECT * FROM avg_shipping_in_days;

DESCRIBE TASK insert_shipping_by_date_rows;
DESCRIBE TASK average_monthly_shipping;
DESCRIBE TASK increment_year_month;

-- ---------------------------------------------------------
-- Step 6: Manual stop (optional — the tree also stops itself
-- automatically once the cursor month reaches 11)
-- ---------------------------------------------------------
ALTER TASK insert_shipping_by_date_rows SUSPEND;

-- ---------------------------------------------------------
-- Step 7: Cleanup
-- DESTRUCTIVE: drops every object created in this lab.
-- ---------------------------------------------------------
DROP TABLE shipping_by_date;
DROP TABLE avg_shipping_in_days;
DROP TABLE year_month;
DROP TASK insert_shipping_by_date_rows;
DROP TASK average_monthly_shipping;
DROP TASK increment_year_month;
DROP TASK stop_tasks;
DROP SCHEMA JAGUAR_TASKS_SCHEMA;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
