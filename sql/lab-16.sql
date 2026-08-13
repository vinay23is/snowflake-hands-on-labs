-- =========================================================
-- Lab 16 - Continuous Data Protection
-- See docs/16-lab-16-continuous-data-protection.md for full explanations.
-- =========================================================

CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;

USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
USE DATABASE JAGUAR_DB;
USE SCHEMA PUBLIC;

-- ---------------------------------------------------------
-- Step 1: Zero-copy clone
-- Original lab cloned TRAINING_DB.TRAININGLAB.LINEITEM (classroom-only);
-- substituted with SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.LINEITEM below.
-- ---------------------------------------------------------
CREATE TABLE lineitem_copy AS
SELECT * FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.LINEITEM;

CREATE TABLE lineitem_clone
    CLONE lineitem_copy;

SELECT COUNT(*) FROM lineitem_copy;
SELECT COUNT(*) FROM lineitem_clone;

-- ---------------------------------------------------------
-- Step 2: Prove independence
-- ---------------------------------------------------------
INSERT INTO lineitem_copy (l_comment, l_shipdate) VALUES
    ('Insert 1 into COPY', '2020-01-01'),
    ('Insert 2 into COPY', '2020-01-02'),
    ('Insert 3 into COPY', '2020-01-03'),
    ('Insert 4 into COPY', '2020-01-04'),
    ('Insert 5 into COPY', '2020-01-05');

SELECT l_comment, l_shipdate
FROM lineitem_copy
WHERE l_shipdate > '2019-12-31';

SELECT l_comment, l_shipdate
FROM lineitem_clone
WHERE l_shipdate > '2019-12-31';

INSERT INTO lineitem_clone (l_comment, l_shipdate) VALUES
    ('Insert 6 into CLONE', '2020-01-01'),
    ('Insert 7 into CLONE', '2020-01-02'),
    ('Insert 8 into CLONE', '2020-01-03'),
    ('Insert 9 into CLONE', '2020-01-04'),
    ('Insert 10 into CLONE', '2020-01-05');

SELECT l_comment, l_shipdate
FROM lineitem_clone
WHERE l_shipdate > '2019-12-31';

SELECT l_comment, l_shipdate
FROM lineitem_copy
WHERE l_shipdate > '2019-12-31';

SELECT l_comment, l_shipdate
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.LINEITEM
WHERE l_shipdate > '2019-12-31';

SELECT a.l_comment AS comment_copy, a.l_shipdate AS shipdate_copy,
    b.l_comment AS comment_clone, b.l_shipdate AS shipdate_clone
FROM lineitem_copy a
JOIN lineitem_clone b ON a.l_shipdate = b.l_shipdate
WHERE a.l_shipdate > '2019-12-30';

-- ---------------------------------------------------------
-- Step 3: UNDROP a table
-- ---------------------------------------------------------
CREATE TABLE testdrop (c1 NUMBER);

SHOW TABLES HISTORY;

-- DESTRUCTIVE: drops testdrop (recovered in the next statement).
DROP TABLE testdrop;

SELECT * FROM testdrop;  -- expected to fail: table was just dropped

SHOW TABLES HISTORY;

UNDROP TABLE testdrop;

SELECT * FROM testdrop;

-- ---------------------------------------------------------
-- Step 4: Recover to a time before a change
-- ---------------------------------------------------------
INSERT INTO testdrop VALUES (1000), (2000), (3000), (4000);

SELECT * FROM testdrop;

-- DESTRUCTIVE: deletes two rows (recovered via Time Travel below).
DELETE FROM testdrop WHERE c1 IN (2000, 3000);

SELECT * FROM testdrop;

-- Replace <query_id_of_the_delete> with the DELETE statement's Query ID
-- from Activity -> Query History.
SELECT *
FROM testdrop BEFORE (STATEMENT => '<query_id_of_the_delete>');

CREATE TABLE testdrop_restored
CLONE testdrop BEFORE (STATEMENT => '<query_id_of_the_delete>');

SELECT * FROM testdrop_restored;

SELECT * FROM testdrop_restored
LEFT JOIN testdrop ON testdrop.c1 = testdrop_restored.c1;

-- DESTRUCTIVE: drops testdrop again (used for the object-naming demo, Step 5).
DROP TABLE testdrop;

SELECT * FROM testdrop;  -- expected to fail

-- ---------------------------------------------------------
-- Step 5: Object-naming constraints
-- ---------------------------------------------------------
CREATE TABLE loaddata1 (c1 NUMBER);

INSERT INTO LoadData1 VALUES (1111), (2222), (3333), (4444);

SELECT * FROM loaddata1;

-- DESTRUCTIVE
DROP TABLE loaddata1;
SELECT * FROM loaddata1;  -- expected to fail

CREATE TABLE loaddata1 (c1 NUMBER);
INSERT INTO loaddata1 VALUES (777), (888), (999);

-- DESTRUCTIVE
DROP TABLE loaddata1;
CREATE TABLE loaddata1 (c1 NUMBER);

-- Expected to FAIL: an active loaddata1 already occupies the name.
UNDROP TABLE loaddata1;

SHOW TABLES HISTORY;

ALTER TABLE loaddata1 RENAME TO loaddata3;
UNDROP TABLE loaddata1;

SELECT * FROM loaddata1;  -- expect 777, 888, 999

ALTER TABLE loaddata1 RENAME TO loaddata2;
UNDROP TABLE loaddata1;

SELECT * FROM loaddata1;  -- expect 1111, 2222, 3333, 4444

SELECT * FROM loaddata1;
SELECT * FROM loaddata2;
SELECT * FROM loaddata3;

SHOW TABLES HISTORY;

-- ---------------------------------------------------------
-- Step 6: Cleanup
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
