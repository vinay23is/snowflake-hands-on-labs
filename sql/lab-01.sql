-- =========================================================
-- Lab 01 - Take a Quick Test Drive
-- See docs/01-lab-01-test-drive.md for full explanations.
-- =========================================================

-- ---------------------------------------------------------
-- Step 4: Recreate warehouse, database, and table with SQL
-- ---------------------------------------------------------
USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
USE DATABASE JAGUAR_DB;
USE SCHEMA PUBLIC;

-- DESTRUCTIVE: drops JAGUAR_DB and every table inside it.
DROP DATABASE JAGUAR_DB;

-- DESTRUCTIVE: drops the warehouse.
DROP WAREHOUSE JAGUAR_WH;

CREATE DATABASE JAGUAR_DB;

CREATE OR REPLACE TABLE JAGUAR_DB.PUBLIC.JAGUAR_TBL (
    id NUMBER(38,0),
    name STRING(10),
    country VARCHAR(20),
    order_date DATE
);

CREATE WAREHOUSE JAGUAR_WH
    WAREHOUSE_SIZE = XSmall
    INITIALLY_SUSPENDED = TRUE
    AUTO_SUSPEND = 300;

-- ---------------------------------------------------------
-- Step 5: Set your default context
-- Replace <your_username> with your actual login name.
-- ---------------------------------------------------------
USE ROLE SECURITYADMIN;
ALTER USER <your_username>
    SET
    DEFAULT_ROLE = SYSADMIN
    DEFAULT_NAMESPACE = JAGUAR_DB.PUBLIC
    DEFAULT_WAREHOUSE = JAGUAR_WH;

-- ---------------------------------------------------------
-- Step 7: Explore sample data
-- ---------------------------------------------------------
USE ROLE SYSADMIN;

SHOW TABLES;

SELECT COUNT(*) FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS;

SELECT * FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.SUPPLIER LIMIT 10;

SELECT MAX(o_totalprice) FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS;

SELECT o_orderpriority, SUM(o_totalprice)
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS
GROUP BY o_orderpriority
ORDER BY SUM(o_totalprice);

SELECT o_orderpriority, SUM(o_totalprice)
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS
GROUP BY o_orderpriority
ORDER BY o_orderpriority;

-- ---------------------------------------------------------
-- Exercise 1: partsupp columns, ordered by part key
-- ---------------------------------------------------------
SELECT ps_partkey, ps_suppkey, ps_availqty
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.PARTSUPP
ORDER BY ps_partkey;

-- ---------------------------------------------------------
-- Exercise 2: total available quantity per part key
-- ---------------------------------------------------------
SELECT ps_partkey, SUM(ps_availqty)
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.PARTSUPP
GROUP BY ps_partkey
ORDER BY ps_partkey;

-- ---------------------------------------------------------
-- Exercise 3: lowest and highest extended price in LINEITEM
-- NOTE: original answer key listed these two values swapped.
-- MIN should be the smaller number (~901.00),
-- MAX should be the larger number (~104949.50).
-- ---------------------------------------------------------
SELECT MIN(l_extendedprice), MAX(l_extendedprice)
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.LINEITEM;

-- ---------------------------------------------------------
-- Step 8: Suspend the warehouse
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
