-- =========================================================
-- Lab 13 - Use High-Performing Functions
-- See docs/13-lab-13-high-performing-functions.md for full explanations.
-- WARNING: this lab queries TPCH_SF100 (~600M rows) and TPCH_SF1000
-- (~6B rows) and will consume more credits/time than earlier labs.
-- =========================================================

CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;

USE ROLE SYSADMIN;
ALTER SESSION SET USE_CACHED_RESULT = FALSE;

USE WAREHOUSE JAGUAR_WH;
USE DATABASE SNOWFLAKE_SAMPLE_DATA;
USE SCHEMA TPCH_SF100;

-- ---------------------------------------------------------
-- Step 1: Approximate count with HyperLogLog
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = 'XSmall';
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH RESUME;

SELECT HLL(l_orderkey) FROM lineitem;

ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH RESUME;

SELECT COUNT(DISTINCT l_orderkey) FROM lineitem;

-- ---------------------------------------------------------
-- Step 2: Approximate percentile estimation (large scale)
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = 'Medium';
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH RESUME;

USE SCHEMA SNOWFLAKE_SAMPLE_DATA.TPCH_SF1000;

SELECT MEDIAN(l_extendedprice) FROM LINEITEM;

ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH RESUME;

SELECT APPROX_PERCENTILE(l_extendedprice, 0.5) FROM LINEITEM;

-- ---------------------------------------------------------
-- Step 3: Cleanup
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
