-- =========================================================
-- Lab 17 - Determine Appropriate Warehouse Sizes
-- See docs/17-lab-17-warehouse-sizing.md for full explanations.
-- COST WARNING: this lab uses Medium/Large/(optional XLarge) warehouses.
-- =========================================================

USE ROLE SYSADMIN;
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
USE SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL;

-- ---------------------------------------------------------
-- Step 1: Baseline on X-Small
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH RESUME;
ALTER SESSION SET USE_CACHED_RESULT = FALSE;
ALTER SESSION SET QUERY_TAG = 'JAGUAR_WH_Sizing';

SELECT cs_bill_customer_sk, cs_order_number, i_product_name, cs_sales_price,
    SUM(cs_sales_price) OVER (
        PARTITION BY cs_order_number
        ORDER BY i_product_name
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS run_sum
FROM catalog_sales, date_dim, item
WHERE cs_sold_date_sk = d_date_sk
AND cs_item_sk = i_item_sk
AND d_year IN (2000) AND d_moy IN (1,2,3,4,5,6)
LIMIT 100;
-- Check the Query Profile's WindowFunction[1] operator for spilling.

-- ---------------------------------------------------------
-- Step 2: Medium
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = Medium;
ALTER WAREHOUSE JAGUAR_WH RESUME;

SELECT cs_bill_customer_sk, cs_order_number, i_product_name, cs_sales_price,
    SUM(cs_sales_price) OVER (
        PARTITION BY cs_order_number
        ORDER BY i_product_name
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS run_sum
FROM catalog_sales, date_dim, item
WHERE cs_sold_date_sk = d_date_sk
AND cs_item_sk = i_item_sk
AND d_year IN (2000) AND d_moy IN (1,2,3,4,5,6)
LIMIT 100;

-- ---------------------------------------------------------
-- Step 3: Large
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = Large;
ALTER WAREHOUSE JAGUAR_WH RESUME;

SELECT cs_bill_customer_sk, cs_order_number, i_product_name, cs_sales_price,
    SUM(cs_sales_price) OVER (
        PARTITION BY cs_order_number
        ORDER BY i_product_name
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS run_sum
FROM catalog_sales, date_dim, item
WHERE cs_sold_date_sk = d_date_sk
AND cs_item_sk = i_item_sk
AND d_year IN (2000) AND d_moy IN (1,2,3,4,5,6)
LIMIT 100;

-- ---------------------------------------------------------
-- Step 4: X-Large (OPTIONAL - higher cost, diminishing returns expected)
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XLarge;
ALTER WAREHOUSE JAGUAR_WH RESUME;

SELECT cs_bill_customer_sk, cs_order_number, i_product_name, cs_sales_price,
    SUM(cs_sales_price) OVER (
        PARTITION BY cs_order_number
        ORDER BY i_product_name
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS run_sum
FROM catalog_sales, date_dim, item
WHERE cs_sold_date_sk = d_date_sk
AND cs_item_sk = i_item_sk
AND d_year IN (2000) AND d_moy IN (1,2,3,4,5,6)
LIMIT 100;

ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;

-- ---------------------------------------------------------
-- Step 5: Compare via INFORMATION_SCHEMA (low latency)
-- ---------------------------------------------------------
SELECT query_id, query_text, warehouse_size, (execution_time / 1000) AS Time_in_seconds
FROM TABLE(INFORMATION_SCHEMA.QUERY_HISTORY_BY_SESSION())
WHERE query_tag = 'JAGUAR_WH_Sizing'
AND WAREHOUSE_SIZE IS NOT NULL
AND QUERY_TYPE LIKE 'SELECT'
ORDER BY start_time DESC;

-- ---------------------------------------------------------
-- Step 6: Compare via ACCOUNT_USAGE (more detail, higher latency)
-- ---------------------------------------------------------
SELECT query_id, query_text, warehouse_size, (execution_time / 1000) AS Time_in_seconds,
    partitions_total, partitions_scanned,
    bytes_spilled_to_local_storage, bytes_spilled_to_remote_storage, query_load_percent
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE query_tag = 'JAGUAR_WH_Sizing'
AND WAREHOUSE_SIZE IS NOT NULL
AND QUERY_TYPE LIKE 'SELECT'
ORDER BY start_time DESC;

-- ---------------------------------------------------------
-- Step 7: Cleanup
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
