-- =========================================================
-- Lab 03 - Understanding and Working with SnowSQL (Optional)
-- See docs/03-lab-03-snowsql.md for full explanations.
-- Run this file's contents through SnowSQL, or paste into Snowsight.
-- =========================================================

-- ---------------------------------------------------------
-- Step 1-2: context and objects (skip if already created in Labs 01-02)
-- ---------------------------------------------------------
USE ROLE SYSADMIN;
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
USE WAREHOUSE JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;
USE DATABASE JAGUAR_DB;

CREATE OR REPLACE TABLE JAGUAR_DB.PUBLIC.JAGUAR_TBL (
    id NUMBER(38,0),
    name STRING(10),
    country VARCHAR(20),
    order_date DATE
);

-- ---------------------------------------------------------
-- Step 3: Insert data (ISO date format used instead of MM/DD/YYYY)
-- ---------------------------------------------------------
INSERT INTO JAGUAR_TBL VALUES (2, 'A', 'UK', '2005-11-02');
INSERT INTO JAGUAR_TBL VALUES (4, 'C', 'SP', '2005-11-02');
INSERT INTO JAGUAR_TBL VALUES (3, 'C', 'DE', '2005-11-02');

INSERT INTO JAGUAR_TBL VALUES
    (1, 'ORDERC007', 'JAPAN', '2005-11-02'),
    (7, 'ORDERF821', 'UK', '2005-11-03'),
    (12, 'ORDERB029', 'USA', '2005-11-03');

SELECT * FROM JAGUAR_TBL
ORDER BY id;

-- ---------------------------------------------------------
-- Step 4: Insert into the MEMBERS table (from Lab 02)
-- ---------------------------------------------------------
INSERT INTO JAGUAR_DB.JAGUAR_SCHEMA.members
VALUES
    (103, 'Barbra', 'Streisand', '2019-10-05', 'silver'),
    (95, 'Ray', 'Bradbury', '2006-06-06', 'bronze'),
    (111, 'Daenerys', 'Targaryen', '2019-02-04', 'gold'),
    (87, 'Homer', 'Simpson', '1998-03-01', 'gold');

SELECT * FROM JAGUAR_DB.JAGUAR_SCHEMA.members;

-- ---------------------------------------------------------
-- Step 5: Exit SnowSQL (SnowSQL CLI only — not valid SQL)
-- ---------------------------------------------------------
-- !exit

-- ---------------------------------------------------------
-- Step 6: Save the block below as script.sql and run with:
--   snowsql -a <account> -u <username> -f script.sql
-- ---------------------------------------------------------
-- USE ROLE SYSADMIN;
-- USE WAREHOUSE JAGUAR_WH;
-- USE DATABASE JAGUAR_DB;
-- USE SCHEMA PUBLIC;
-- SELECT * FROM JAGUAR_TBL;
