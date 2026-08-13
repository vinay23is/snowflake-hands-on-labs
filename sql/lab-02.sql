-- =========================================================
-- Lab 02 - Work with Storage and Compute
-- See docs/02-lab-02-storage-and-compute.md for full explanations.
-- =========================================================

-- ---------------------------------------------------------
-- Step 2: Create and organize objects
-- ---------------------------------------------------------
USE ROLE SYSADMIN;

CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;

CREATE SCHEMA JAGUAR_DB.JAGUAR_SCHEMA;

USE SCHEMA JAGUAR_DB.JAGUAR_SCHEMA;

CREATE TABLE members (
    id INT,
    first_name VARCHAR(20),
    last_name VARCHAR(30),
    member_since DATE,
    level VARCHAR(6)
);

SELECT * FROM members;

-- ---------------------------------------------------------
-- Step 3: Review storage usage
-- ---------------------------------------------------------
SELECT *
FROM TABLE(INFORMATION_SCHEMA.DATABASE_STORAGE_USAGE_HISTORY(
    DATEADD('days', -10, CURRENT_DATE()), CURRENT_DATE()
));

-- ---------------------------------------------------------
-- Step 4: Run a query with no virtual warehouse
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SUSPEND;

USE SCHEMA SNOWFLAKE_SAMPLE_DATA.TPCH_SF1;

ALTER SESSION SET USE_CACHED_RESULT = FALSE;

SELECT MIN(l_orderkey), MAX(l_orderkey), COUNT(*)
FROM lineitem;
-- Check the query profile for this query: it should say METADATA-BASED RESULT.

-- ---------------------------------------------------------
-- Step 5: Work with virtual warehouses
-- ---------------------------------------------------------
CREATE WAREHOUSE JAGUAR_WH2
    WAREHOUSE_SIZE = XSMALL
    AUTO_RESUME = TRUE
    AUTO_SUSPEND = 300
    MIN_CLUSTER_COUNT = 1
    MAX_CLUSTER_COUNT = 1
    INITIALLY_SUSPENDED = TRUE
    COMMENT = 'Another warehouse for completing labs';

SHOW WAREHOUSES;

ALTER WAREHOUSE JAGUAR_WH2
    SET
    WAREHOUSE_SIZE = Small
    AUTO_SUSPEND = 600
    MAX_CLUSTER_COUNT = 3;

SHOW WAREHOUSES LIKE 'JAGUAR%';

ALTER SESSION SET USE_CACHED_RESULT = FALSE;

SELECT *
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.NATION
LIMIT 10;

ALTER WAREHOUSE JAGUAR_WH2 SUSPEND;

SHOW WAREHOUSES LIKE 'JAGUAR%';

ALTER WAREHOUSE JAGUAR_WH2 SET WAREHOUSE_SIZE = XSmall;

-- Expected: this second SUSPEND may return
-- "Invalid state. Warehouse JAGUAR_WH2 cannot be suspended." - that's fine,
-- it just means the warehouse was already suspended.
ALTER WAREHOUSE JAGUAR_WH2 SUSPEND;

-- DESTRUCTIVE: drops JAGUAR_WH2 (JAGUAR_WH is untouched).
DROP WAREHOUSE JAGUAR_WH2;

SHOW WAREHOUSES LIKE 'JAGUAR%';

-- ---------------------------------------------------------
-- Cleanup: resize and suspend the main warehouse
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
