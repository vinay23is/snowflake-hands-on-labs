-- =========================================================
-- Lab 09 - Loading and Unloading Structured Data
-- See docs/09-lab-09-loading-unloading-data.md for full explanations.
-- Data file used: data/region.tbl
-- =========================================================

USE ROLE SYSADMIN;
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
USE WAREHOUSE JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;
USE SCHEMA JAGUAR_DB.PUBLIC;

-- ---------------------------------------------------------
-- Step 1: Create table and file formats
-- ---------------------------------------------------------
CREATE OR REPLACE TABLE REGION (
    R_REGIONKEY NUMBER(38,0) NOT NULL,
    R_NAME      VARCHAR(25)  NOT NULL,
    R_COMMENT   VARCHAR(152)
);

CREATE OR REPLACE FILE FORMAT MYPIPEFORMAT
    TYPE = CSV
    COMPRESSION = NONE
    FIELD_DELIMITER = '|'
    FILE_EXTENSION = 'tbl'
    ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE;

CREATE OR REPLACE FILE FORMAT MYGZIPPIPEFORMAT
    TYPE = CSV
    COMPRESSION = GZIP
    FIELD_DELIMITER = '|'
    FILE_EXTENSION = 'tbl'
    ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE;

-- ---------------------------------------------------------
-- Step 2: Create a stage and load region.tbl
-- Upload data/region.tbl to @region_stage before running COPY INTO.
-- SnowSQL: PUT file:///path/to/data/region.tbl @region_stage;
-- ---------------------------------------------------------
CREATE OR REPLACE STAGE region_stage
    FILE_FORMAT = MYPIPEFORMAT;

LIST @region_stage;

COPY INTO REGION
FROM @region_stage
FILES = ('region.tbl')
FILE_FORMAT = (FORMAT_NAME = MYPIPEFORMAT);

SELECT * FROM REGION;

-- ---------------------------------------------------------
-- Step 3: Load a gzip-compressed version
-- ---------------------------------------------------------
TRUNCATE TABLE region;

LIST @region_stage;

COPY INTO region
FROM @region_stage
FILES = ('region.tbl.gz')
FILE_FORMAT = (FORMAT_NAME = MYGZIPPIPEFORMAT);

SELECT * FROM region;

-- ---------------------------------------------------------
-- Step 4: Generate a CSV for the Load Data wizard
-- ---------------------------------------------------------
SELECT R_REGIONKEY, R_NAME, REPLACE(R_COMMENT, ',') AS R_COMMENT FROM region;
-- Download this result as CSV, then use Snowsight's Load Data wizard
-- (Data -> Databases -> JAGUAR_DB -> PUBLIC -> Tables -> REGION -> Load Data)
-- with a new MYCSVFORMAT file format, choosing "Continue loading valid
-- data from the file" so the header row error doesn't block the load.

SELECT * FROM region;  -- Expect 10 rows after this step

-- ---------------------------------------------------------
-- Step 5: Unload to the table stage
-- ---------------------------------------------------------
CREATE OR REPLACE TABLE REGION AS
SELECT * FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.REGION;

COPY INTO @%region
FROM region
FILE_FORMAT = (FORMAT_NAME = MYPIPEFORMAT);

LIST @%region;

-- OPTIONAL (SnowSQL only): GET @%region file:///path/to/local/dir/ ;

REMOVE @%region;

-- ---------------------------------------------------------
-- Step 6: Unload a JOIN result to a named stage
-- ---------------------------------------------------------
SELECT *
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.REGION r
JOIN SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.NATION n ON r.r_regionkey = n.n_regionkey;

CREATE OR REPLACE STAGE mystage;

COPY INTO @mystage FROM (
    SELECT * FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.REGION r
    JOIN SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.NATION n ON r.r_regionkey = n.n_regionkey
);

LIST @mystage;

-- OPTIONAL (SnowSQL only): GET @mystage file:///path/to/local/dir/ ;

REMOVE @mystage;

-- DESTRUCTIVE: drops the named stage.
DROP STAGE mystage;

-- ---------------------------------------------------------
-- Step 7: Cleanup
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
