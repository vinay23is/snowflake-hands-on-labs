-- =========================================================
-- Lab 12 - Create User-Defined Functions and Stored Procedures
-- See docs/12-lab-12-udfs-stored-procedures.md for full explanations.
-- =========================================================

USE ROLE SYSADMIN;
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
USE WAREHOUSE JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;
USE SCHEMA JAGUAR_DB.PUBLIC;

-- ---------------------------------------------------------
-- Step 1: JavaScript scalar UDF
-- ---------------------------------------------------------
CREATE OR REPLACE FUNCTION Convert2Meters(lengthInput DOUBLE, InputScale STRING)
    RETURNS DOUBLE
    LANGUAGE javascript
    AS
    $$
    var scale_UC = INPUTSCALE.toUpperCase();
    switch(scale_UC) {
        case 'INCH':
            return (LENGTHINPUT * 0.0254);
        case 'FEET':
            return (LENGTHINPUT * 0.3048);
        case 'YARD':
            return (LENGTHINPUT * 0.9144);
        default:
            return null;
    }
    $$;

SELECT Convert2Meters(10, 'yard');

-- ---------------------------------------------------------
-- Step 2: SQL scalar UDF
-- ---------------------------------------------------------
CREATE OR REPLACE FUNCTION order_cnt(custkey NUMBER(38,0))
    RETURNS NUMBER(38,0)
    AS
    $$
        SELECT COUNT(1) FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS WHERE o_custkey = custkey
    $$;

SELECT c_name, c_address, order_cnt(c_custkey)
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.CUSTOMER LIMIT 10;

-- ---------------------------------------------------------
-- Step 3: JavaScript stored procedure
-- ---------------------------------------------------------
CREATE OR REPLACE PROCEDURE ChangeWHSize(wh_name STRING, wh_size STRING)
    RETURNS STRING
    LANGUAGE javascript
    STRICT
    EXECUTE AS OWNER
    AS
    $$
    var wh_size_UC = WH_SIZE.toUpperCase();
    switch(wh_size_UC) {
        case 'XSMALL':
        case 'SMALL':
        case 'MEDIUM':
        case 'LARGE':
            break;
        case 'XLARGE':
        case 'X-LARGE':
        case 'XXLARGE':
        case 'X2LARGE':
        case '2X-LARGE':
        case 'XXXLARGE':
        case 'X3LARGE':
        case '3X-LARGE':
        case 'X4LARGE':
        case '4X-LARGE':
            return "Size: " + WH_SIZE + " is too large";
        default:
            return "Size: " + WH_SIZE + " is not valid";
    }

    var sql_command =
        "ALTER WAREHOUSE IF EXISTS " + WH_NAME + " SET WAREHOUSE_SIZE = " + WH_SIZE;
    try {
        snowflake.execute({sqlText: sql_command});
        return "Succeeded.";
    } catch (err) {
        return "Failed: " + err;
    }
    $$;

CALL ChangeWHSize('JAGUAR_WH', 'small');

CALL ChangeWHSize('JAGUAR_WH', 'XLARGE');

-- ---------------------------------------------------------
-- Step 4: Cleanup
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
