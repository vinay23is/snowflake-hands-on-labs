-- =========================================================
-- Lab 14 - Access Control and User Management
-- See docs/14-lab-14-access-control.md for full explanations.
-- NOTE: CREATE ROLE / DROP ROLE / GRANT ROLE ... TO USER require
-- SECURITYADMIN. Granting privileges on data objects uses SYSADMIN.
-- =========================================================

CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;

-- ---------------------------------------------------------
-- Step 1: Inspect existing grants
-- Replace <your_username> with your actual login name.
-- ---------------------------------------------------------
SHOW GRANTS TO USER <your_username>;
SHOW GRANTS TO ROLE SYSADMIN;
SHOW GRANTS TO ROLE SECURITYADMIN;

-- ---------------------------------------------------------
-- Step 2: Create custom roles and grant them
-- ---------------------------------------------------------
USE ROLE SECURITYADMIN;

CREATE ROLE JAGUAR_CLASSIFIED;
CREATE ROLE JAGUAR_GENERAL;

GRANT ROLE JAGUAR_CLASSIFIED, JAGUAR_GENERAL TO ROLE SYSADMIN;
GRANT ROLE JAGUAR_CLASSIFIED, JAGUAR_GENERAL TO USER <your_username>;

USE ROLE SYSADMIN;

CREATE WAREHOUSE JAGUAR_SHARED_WH;

GRANT USAGE ON WAREHOUSE JAGUAR_SHARED_WH TO ROLE JAGUAR_CLASSIFIED;
GRANT USAGE ON WAREHOUSE JAGUAR_SHARED_WH TO ROLE JAGUAR_GENERAL;

CREATE DATABASE JAGUAR_CLASSIFIED_DB;

GRANT USAGE ON DATABASE JAGUAR_CLASSIFIED_DB TO ROLE JAGUAR_CLASSIFIED;
GRANT USAGE ON ALL SCHEMAS IN DATABASE JAGUAR_CLASSIFIED_DB TO ROLE JAGUAR_CLASSIFIED;
GRANT CREATE TABLE ON ALL SCHEMAS IN DATABASE JAGUAR_CLASSIFIED_DB TO ROLE JAGUAR_CLASSIFIED;

-- ---------------------------------------------------------
-- Step 3: Test privilege boundaries
-- ---------------------------------------------------------
USE ROLE JAGUAR_CLASSIFIED;
USE DATABASE JAGUAR_CLASSIFIED_DB;
USE SCHEMA PUBLIC;

CREATE TABLE SUPER_SECRET_TBL (id INT);

INSERT INTO SUPER_SECRET_TBL VALUES (1), (10), (30);

GRANT SELECT ON SUPER_SECRET_TBL TO ROLE JAGUAR_GENERAL;

-- Expected to FAIL: JAGUAR_GENERAL has SELECT but no USAGE yet.
USE ROLE JAGUAR_GENERAL;
SELECT * FROM JAGUAR_CLASSIFIED_DB.PUBLIC.SUPER_SECRET_TBL;

-- Fix: grant USAGE on the database and schema too.
USE ROLE SYSADMIN;
GRANT USAGE ON DATABASE JAGUAR_CLASSIFIED_DB TO ROLE JAGUAR_GENERAL;
GRANT USAGE ON ALL SCHEMAS IN DATABASE JAGUAR_CLASSIFIED_DB TO ROLE JAGUAR_GENERAL;

-- Now expected to SUCCEED.
USE ROLE JAGUAR_GENERAL;
SELECT * FROM JAGUAR_CLASSIFIED_DB.PUBLIC.SUPER_SECRET_TBL;

-- ---------------------------------------------------------
-- Step 4: Cleanup custom objects
-- DESTRUCTIVE: drops JAGUAR_CLASSIFIED_DB and the practice roles.
-- ---------------------------------------------------------
USE ROLE SYSADMIN;
DROP DATABASE JAGUAR_CLASSIFIED_DB;

USE ROLE SECURITYADMIN;
DROP ROLE JAGUAR_CLASSIFIED;
DROP ROLE JAGUAR_GENERAL;

-- ---------------------------------------------------------
-- Step 5: Parent and child roles
-- ---------------------------------------------------------
USE ROLE SECURITYADMIN;

CREATE ROLE JAGUAR_child;
CREATE ROLE JAGUAR_parent;
GRANT ROLE JAGUAR_child, JAGUAR_parent TO ROLE SYSADMIN;
GRANT ROLE JAGUAR_child, JAGUAR_parent TO USER <your_username>;

USE ROLE SYSADMIN;

GRANT USAGE ON WAREHOUSE JAGUAR_WH TO ROLE JAGUAR_child;
GRANT USAGE ON DATABASE JAGUAR_DB TO ROLE JAGUAR_child;
GRANT USAGE ON SCHEMA JAGUAR_DB.PUBLIC TO ROLE JAGUAR_child;
GRANT CREATE TABLE ON SCHEMA JAGUAR_DB.PUBLIC TO ROLE JAGUAR_child;

USE ROLE JAGUAR_child;
USE WAREHOUSE JAGUAR_WH;
USE DATABASE JAGUAR_DB;
USE SCHEMA JAGUAR_DB.PUBLIC;

CREATE TABLE genealogy (name STRING, age INTEGER, mother STRING, father STRING);

SHOW TABLES LIKE '%genealogy%';

-- Expected: 0 rows, JAGUAR_parent has no relationship to JAGUAR_child yet.
USE ROLE JAGUAR_parent;
SHOW TABLES LIKE '%genealogy%';

-- Wire the hierarchy: child beneath parent.
USE ROLE SECURITYADMIN;
GRANT ROLE JAGUAR_child TO ROLE JAGUAR_parent;

-- Expected: now visible.
USE ROLE JAGUAR_parent;
SHOW TABLES LIKE '%genealogy%';

-- ---------------------------------------------------------
-- Step 6: Cleanup
-- ---------------------------------------------------------
USE ROLE SYSADMIN;
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
