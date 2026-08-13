-- =========================================================
-- Lab 06 - Work with Database Objects
-- See docs/06-lab-06-database-objects.md for full explanations.
-- =========================================================

USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
USE DATABASE JAGUAR_DB;
USE SCHEMA PUBLIC;

-- ---------------------------------------------------------
-- Step 1: Permanent, temporary, and transient tables
-- ---------------------------------------------------------
CREATE TABLE permanent (id INT, first VARCHAR(20), last VARCHAR(30));
CREATE TEMPORARY TABLE temp (id INT, first VARCHAR(20), last VARCHAR(30));
CREATE TRANSIENT TABLE transient (id INT, first VARCHAR(20), last VARCHAR(30));

SHOW TABLES;

-- Run the above USE + SHOW TABLES in a second worksheet: `temp` will not
-- appear there because temporary tables are session-scoped.

-- DESTRUCTIVE: drops the transient table.
DROP TABLE transient;

-- ---------------------------------------------------------
-- Step 2: Insert, alter, and describe
-- ---------------------------------------------------------
INSERT INTO permanent
VALUES (1, 'Jarit', 'Johnson'),
       (2, 'Shayla', 'Nguyen'),
       (3, 'Peewee', 'Herman');

SELECT * FROM permanent;

ALTER TABLE permanent ADD COLUMN comments STRING;

SELECT * FROM permanent;

DESCRIBE TABLE permanent;

ALTER TABLE permanent
    MODIFY COLUMN comments
    SET DATA TYPE VARCHAR(1000);

-- DESTRUCTIVE: drops the comments column (any data in it is lost).
ALTER TABLE permanent DROP COLUMN comments;
ALTER TABLE permanent ADD COLUMN comments VARCHAR(1000);

DESCRIBE TABLE permanent;

-- ---------------------------------------------------------
-- Step 3: Create a table from a query
-- ---------------------------------------------------------
CREATE TABLE my_orders AS
SELECT $1 AS key, $3 AS status, $4 AS price, $5 AS date, $6 AS priority
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS;

SELECT * FROM my_orders LIMIT 10;

CREATE TABLE like_orders LIKE SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS;

SELECT * FROM like_orders;  -- 0 rows expected

-- DESTRUCTIVE: drops like_orders (empty table, safe).
DROP TABLE like_orders;

-- ---------------------------------------------------------
-- Step 4: Auto-increment and default columns
-- ---------------------------------------------------------
CREATE OR REPLACE TABLE autoincDefault_demo (
    part_num integer AUTOINCREMENT,
    part_name varchar(30),
    restocking_fee number(8,2) DEFAULT 5.50
);

INSERT INTO autoincDefault_demo (part_name) VALUES ('Wheel'), ('Tires');
SELECT * FROM autoincDefault_demo;

INSERT INTO autoincDefault_demo (part_name, restocking_fee)
VALUES ('Engine Block', 25), ('Transmission', 75.50);
SELECT * FROM autoincDefault_demo;

-- ---------------------------------------------------------
-- Step 5: Views
-- NOTE: CREATE MATERIALIZED VIEW requires Enterprise Edition or higher.
-- Skip the materialized-view statements if your account is Standard Edition.
-- ---------------------------------------------------------
CREATE VIEW orders_view(status, date, price) AS
    SELECT status, date, SUM(price) FROM my_orders
    GROUP BY status, date;

CREATE SECURE VIEW s_orders_view(status, date, price) AS
    SELECT status, date, SUM(price) FROM my_orders
    GROUP BY status, date;

CREATE MATERIALIZED VIEW m_orders_view(status, date, price) AS
    SELECT status, date, SUM(price) FROM my_orders
    GROUP BY status, date;

SHOW VIEWS;

CREATE OR REPLACE TABLE members (
    id INT, first_name VARCHAR(20),
    last_name VARCHAR(30),
    member_since DATE,
    level VARCHAR(6)
);

INSERT INTO members
VALUES
    (103, 'Barbra', 'Streisand', '2019-10-05', 'silver'),
    (95, 'Ray', 'Bradbury', '2006-06-06', 'bronze'),
    (111, 'Daenerys', 'Targaryen', '2019-02-04', 'gold'),
    (87, 'Homer', 'Simpson', '1998-03-01', 'gold');

CREATE SECURE MATERIALIZED VIEW sm_view
    AS SELECT first_name, last_name FROM members;

-- ---------------------------------------------------------
-- Step 6: Compare view performance
-- ---------------------------------------------------------
SELECT * FROM orders_view;

ALTER WAREHOUSE JAGUAR_WH SUSPEND;
SELECT * FROM s_orders_view;

ALTER WAREHOUSE JAGUAR_WH SUSPEND;
SELECT * FROM m_orders_view;

-- ---------------------------------------------------------
-- Step 7: Cleanup
-- DESTRUCTIVE: drops all four lab views.
-- ---------------------------------------------------------
DROP VIEW orders_view;
DROP VIEW s_orders_view;
DROP MATERIALIZED VIEW m_orders_view;
DROP MATERIALIZED VIEW sm_view;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
