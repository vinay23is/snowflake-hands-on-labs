-- =========================================================
-- Lab 05 - Explore Snowflake Caching
-- See docs/05-lab-05-caching.md for full explanations.
-- =========================================================

CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;

USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
USE SCHEMA SNOWFLAKE_SAMPLE_DATA.TPCH_SF100;

-- ---------------------------------------------------------
-- Step 1: Metadata cache
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SUSPEND;  -- may error if already suspended; safe to ignore

SELECT MIN(l_orderkey), MAX(l_orderkey), COUNT(*) FROM lineitem;
-- Check query profile: expect METADATA-BASED RESULT.

-- ---------------------------------------------------------
-- Step 2: Data cache in the compute cluster
-- ---------------------------------------------------------
ALTER SESSION SET USE_CACHED_RESULT = FALSE;

SELECT l_returnflag, l_linestatus,
    SUM(l_quantity) AS sum_qty,
    SUM(l_extendedprice) AS sum_base_price,
    SUM(l_extendedprice * (l_discount)) AS sum_disc_price,
    SUM(l_extendedprice * (l_discount) * (1 + l_tax)) AS sum_charge,
    AVG(l_quantity) AS avg_qty,
    AVG(l_extendedprice) AS avg_price,
    AVG(l_discount) AS avg_disc,
    COUNT(*) AS count_order
FROM lineitem
WHERE l_shipdate <= DATEADD(day, 90, TO_DATE('1998-12-01'))
GROUP BY l_returnflag, l_linestatus
ORDER BY l_returnflag, l_linestatus;

SELECT l_returnflag, l_linestatus,
    SUM(l_quantity) AS sum_qty,
    SUM(l_extendedprice) AS sum_base_price,
    SUM(l_extendedprice * (l_discount)) AS sum_disc_price,
    SUM(l_extendedprice * (l_discount) * (1 + l_tax)) AS sum_charge,
    AVG(l_quantity) AS avg_qty,
    AVG(l_extendedprice) AS avg_price,
    AVG(l_discount) AS avg_disc,
    COUNT(*) AS count_order
FROM lineitem
WHERE l_shipdate <= DATEADD(day, 90, TO_DATE('1998-12-01'))
AND l_extendedprice <= 20000
GROUP BY l_returnflag, l_linestatus
ORDER BY l_returnflag, l_linestatus;

SELECT l_orderkey,
    SUM(l_extendedprice * (l_discount)) AS revenue,
    o_orderdate, o_shippriority
FROM customer, orders, lineitem
WHERE c_mktsegment = 'BUILDING'
    AND c_custkey = o_custkey
    AND l_orderkey = o_orderkey
    AND o_orderdate < TO_DATE('1995-03-15')
    AND l_shipdate > TO_DATE('1995-03-15')
GROUP BY l_orderkey, o_orderdate, o_shippriority
ORDER BY 2 DESC, o_orderdate
LIMIT 10;

-- ---------------------------------------------------------
-- Step 3: Query result cache
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER SESSION SET USE_CACHED_RESULT = TRUE;

USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
USE SCHEMA SNOWFLAKE_SAMPLE_DATA.TPCH_SF100;

SELECT l_returnflag, l_linestatus,
    SUM(l_quantity) AS JAGUAR_sum_qty,
    SUM(l_extendedprice) AS sum_base_price,
    SUM(l_extendedprice * (l_discount)) AS sum_disc_price,
    SUM(l_extendedprice * (l_discount) * (1 + l_tax)) AS sum_charge,
    AVG(l_quantity) AS avg_qty,
    AVG(l_extendedprice) AS avg_price,
    AVG(l_discount) AS avg_disc,
    COUNT(*) AS count_order
FROM lineitem
WHERE l_shipdate <= DATEADD(day, 90, TO_DATE('1998-12-01'))
GROUP BY l_returnflag, l_linestatus
ORDER BY l_returnflag, l_linestatus;

ALTER WAREHOUSE JAGUAR_WH SUSPEND;

-- Re-run the identical query above: expect near-instant result with the
-- warehouse still suspended (query result cache, no compute needed).
SELECT l_returnflag, l_linestatus,
    SUM(l_quantity) AS JAGUAR_sum_qty,
    SUM(l_extendedprice) AS sum_base_price,
    SUM(l_extendedprice * (l_discount)) AS sum_disc_price,
    SUM(l_extendedprice * (l_discount) * (1 + l_tax)) AS sum_charge,
    AVG(l_quantity) AS avg_qty,
    AVG(l_extendedprice) AS avg_price,
    AVG(l_discount) AS avg_disc,
    COUNT(*) AS count_order
FROM lineitem
WHERE l_shipdate <= DATEADD(day, 90, TO_DATE('1998-12-01'))
GROUP BY l_returnflag, l_linestatus
ORDER BY l_returnflag, l_linestatus;

-- ---------------------------------------------------------
-- Step 4: Break the result cache with a changed alias
-- ---------------------------------------------------------
SELECT l_returnflag, l_linestatus,
    SUM(l_quantity) AS JAGUAR_sum_qty_new,
    SUM(l_extendedprice) AS sum_base_price,
    SUM(l_extendedprice * (l_discount)) AS sum_disc_price,
    SUM(l_extendedprice * (l_discount) * (1 + l_tax)) AS sum_charge,
    AVG(l_quantity) AS avg_qty,
    AVG(l_extendedprice) AS avg_price,
    AVG(l_discount) AS avg_disc,
    COUNT(*) AS count_order
FROM lineitem
WHERE l_shipdate <= DATEADD(day, 90, TO_DATE('1998-12-01'))
GROUP BY l_returnflag, l_linestatus
ORDER BY l_returnflag, l_linestatus;

-- ---------------------------------------------------------
-- Step 5: Cleanup
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
