-- =========================================================
-- Lab 08 - Review the Query Profile
-- See docs/08-lab-08-query-profile.md for full explanations.
-- =========================================================

USE ROLE SYSADMIN;
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
USE SCHEMA SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL;

ALTER SESSION SET USE_CACHED_RESULT = FALSE;

-- ---------------------------------------------------------
-- Step 1: EXPLAIN with LIMIT
-- ---------------------------------------------------------
EXPLAIN
SELECT c_customer_sk,
    c_customer_id,
    c_last_name,
    (ca_street_number || ' ' || ca_street_name),
    ca_city, ca_state
FROM customer, customer_address
WHERE c_customer_id = ca_address_id
AND c_customer_sk BETWEEN 100000 AND 600000
ORDER BY ca_city, ca_state
LIMIT 10;

-- ---------------------------------------------------------
-- Step 2: Run the query for real
-- ---------------------------------------------------------
SELECT c_customer_sk,
    c_customer_id,
    c_last_name,
    (ca_street_number || ' ' || ca_street_name),
    ca_city, ca_state
FROM customer, customer_address
WHERE c_customer_id = ca_address_id
AND c_customer_sk BETWEEN 100000 AND 600000
ORDER BY ca_city, ca_state
LIMIT 10;
-- Open the Query Profile from the results pane (Step 3).

-- ---------------------------------------------------------
-- Step 4: EXPLAIN without LIMIT
-- ---------------------------------------------------------
EXPLAIN
SELECT c_customer_sk,
    c_customer_id,
    c_last_name,
    (ca_street_number || ' ' || ca_street_name),
    ca_city, ca_state
FROM customer, customer_address
WHERE c_customer_id = ca_address_id
AND c_customer_sk BETWEEN 100000 AND 600000
ORDER BY ca_city, ca_state;

-- ---------------------------------------------------------
-- Step 5: Run without LIMIT or EXPLAIN
-- ---------------------------------------------------------
SELECT c_customer_sk,
    c_customer_id,
    c_last_name,
    (ca_street_number || ' ' || ca_street_name),
    ca_city, ca_state
FROM customer, customer_address
WHERE c_customer_id = ca_address_id
AND c_customer_sk BETWEEN 100000 AND 600000
ORDER BY ca_city, ca_state;
-- Open the Query Profile and compare to Step 3.

-- Step 6: browse Activity -> Query History in Snowsight to view other
-- recent queries' profiles.

-- ---------------------------------------------------------
-- Step 7: Cleanup
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
