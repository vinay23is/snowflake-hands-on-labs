-- =========================================================
-- Lab 07 - Practicing Query Fundamentals
-- See docs/07-lab-07-query-fundamentals.md for full explanations.
-- =========================================================

CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;

USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
USE DATABASE JAGUAR_DB;
USE SCHEMA PUBLIC;

-- ---------------------------------------------------------
-- Step 1-2: SELECT fundamentals, CASE, casting
-- ---------------------------------------------------------
SELECT (22 + 47 + 1184), 'My String', CURRENT_TIME();

SELECT
    (22 + 47 + 1184) AS total,
    'My String' AS label,
    CURRENT_TIME() AS query_time;

SELECT
    CASE
        WHEN RANDOM() > 0 THEN 'POSITIVE'
        WHEN RANDOM() < 0 THEN 'NEGATIVE'
        ELSE 'Zero'
    END,
    CASE
        WHEN RANDOM(2) > 0 THEN 'POSITIVE'
        WHEN RANDOM(2) < 0 THEN 'NEGATIVE'
        ELSE 'Zero'
    END;

CREATE TABLE test (num NUMBER(4,2));

INSERT INTO test (num) VALUES (2);
INSERT INTO test (num) VALUES (2.57);
INSERT INTO test (num) VALUES (4.5);
INSERT INTO test (num) VALUES (1.22);

SELECT * FROM test;

SELECT num::INTEGER AS value FROM test;

-- ---------------------------------------------------------
-- Step 3: DISTINCT
-- ---------------------------------------------------------
USE DATABASE SNOWFLAKE_SAMPLE_DATA;
USE SCHEMA TPCH_SF1;

SELECT r_regionkey, r_name, r_comment FROM region;

SELECT COUNT(r_name) FROM (SELECT DISTINCT r_name FROM region);

SELECT DISTINCT r_name FROM region;

-- ---------------------------------------------------------
-- Step 4: WHERE and LIMIT
-- ---------------------------------------------------------
SELECT * FROM ORDERS LIMIT 10;
SELECT TOP 10 * FROM ORDERS;

SELECT DISTINCT o_orderstatus FROM ORDERS;

SELECT * FROM orders WHERE o_orderstatus = 'F';

SELECT COUNT(*) FROM ORDERS WHERE o_orderstatus = 'P';

SELECT COUNT(*) FROM ORDERS WHERE o_orderstatus IN ('P', 'O');

SELECT * FROM ORDERS WHERE o_orderdate = '1992-07-21';

-- Exercise 2: order for the customer with account balance 3942.58
SELECT *
FROM orders
WHERE o_custkey = (
    SELECT c_custkey FROM customer WHERE c_acctbal = 3942.58
);

-- ---------------------------------------------------------
-- Step 5: LIMIT without ORDER BY (non-determinism demo)
-- ---------------------------------------------------------
ALTER SESSION SET USE_CACHED_RESULT = FALSE;

SELECT * FROM lineitem LIMIT 3;   -- run several times and compare
SELECT * FROM nation LIMIT 3;     -- run several times and compare

-- ---------------------------------------------------------
-- Step 6: GROUP BY, HAVING, ORDER BY
-- ---------------------------------------------------------
SELECT o_orderstatus, SUM(o_totalprice) FROM orders
GROUP BY o_orderstatus;

-- Exercise 4: sum of orders by date, before 1998-01-01, most recent first
SELECT o_orderdate, SUM(o_totalprice) AS total_price
FROM orders
WHERE o_orderdate < '1998-01-01'
GROUP BY o_orderdate
ORDER BY o_orderdate DESC;

-- Exercise 5: min/max/avg account balance by market segment
SELECT c_mktsegment,
    MIN(c_acctbal) AS min_balance,
    MAX(c_acctbal) AS max_balance,
    AVG(c_acctbal) AS avg_balance
FROM customer
GROUP BY c_mktsegment;

-- Exercise 6: supplier total balance per nation, over $2,000,000
SELECT s_nationkey, SUM(s_acctbal) AS total_balance
FROM supplier
GROUP BY s_nationkey
HAVING SUM(s_acctbal) > 2000000;

-- Exercise 7: orders by priority, then total price descending
SELECT *
FROM orders
ORDER BY o_orderpriority, o_totalprice DESC;

-- Exercise 8: part counts by container type
SELECT p_container, COUNT(*) AS part_count
FROM part
GROUP BY p_container
ORDER BY part_count DESC;

USE SCHEMA JAGUAR_DB.PUBLIC;

-- ---------------------------------------------------------
-- Step 7: JOIN
-- ---------------------------------------------------------
CREATE TABLE characters (id INTEGER, name VARCHAR(6), num FLOAT);

INSERT INTO characters VALUES
    (1, 'Thanos', 10.012),
    (2, 'Bess', 3.00),
    (3, 'Tucker', 5),
    (4, 'Moana', 17.003),
    (5, 'Hobson', 123.42124),
    (6, 'Kitty', 14);

CREATE TABLE movies (id NUMBER(4,2), title VARCHAR(25), num INTEGER);

INSERT INTO movies VALUES
    (1, 'Endgame', 13),
    (2, 'Porgy and Bess', 3),
    (3, 'Tucker & Dale vs Evil', 7),
    (4, 'Moana', 5),
    (5, 'Arthur', 14),
    (6, 'Gunsmoke', 22);

SELECT * FROM characters
JOIN movies ON characters.id = movies.id;

-- Exercise 9: limited columns
SELECT characters.id, characters.name, movies.title
FROM characters
JOIN movies ON characters.id = movies.id;

-- Exercise 10: join on id=num, and on name=title
SELECT * FROM characters
JOIN movies ON characters.id = movies.num;

SELECT * FROM characters
JOIN movies ON characters.name = movies.title;

-- ---------------------------------------------------------
-- Step 8: Outer joins
-- ---------------------------------------------------------
SELECT * FROM characters LEFT OUTER JOIN movies ON characters.id = movies.num;

-- Exercise 11: RIGHT OUTER JOIN and FULL JOIN
SELECT * FROM characters RIGHT OUTER JOIN movies ON characters.id = movies.num;

SELECT * FROM characters FULL JOIN movies ON characters.id = movies.num;

-- ---------------------------------------------------------
-- Step 9: PIVOT
-- ---------------------------------------------------------
CREATE TABLE weekly_sales (name VARCHAR(10), day VARCHAR(3), amount NUMBER(8,2));

INSERT INTO weekly_sales VALUES
    ('Fred', 'MON', 913.24), ('Fred', 'WED', 1256.87), ('Rita', 'THU', 10.45),
    ('Mark', 'TUE', 893.45), ('Mark', 'TUE', 2240.00), ('Fred', 'MON', 43.99),
    ('Mark', 'MON', 257.30), ('Fred', 'FRI', 1000.27), ('Fred', 'WED', 924.34),
    ('Rita', 'WED', 355.60), ('Rita', 'MON', 129.00), ('Fred', 'WED', 3092.56),
    ('Fred', 'TUE', 449.00), ('Mark', 'MON', 289.12), ('Fred', 'FRI', 900.57),
    ('Rita', 'THU', 1200.00), ('Fred', 'THU', 1100.95), ('Fred', 'MON', 523.33),
    ('Fred', 'TUE', 972.33), ('Fred', 'MON', 4500.87), ('Fred', 'WED', 35.90),
    ('Rita', 'MON', 28.90), ('Mark', 'FRI', 1466.02), ('Fred', 'MON', 3022.45),
    ('Mark', 'TUE', 256.88), ('Fred', 'MON', 449.00), ('Rita', 'FRI', 294.56),
    ('Fred', 'MON', 882.56), ('Fred', 'WED', 1193.20), ('Rita', 'WED', 88.90),
    ('Mark', 'WED', 10.37), ('Fred', 'THU', 2345.00), ('Fred', 'TUE', 2638.76),
    ('Rita', 'TUE', 988.26), ('Fred', 'THU', 3400.23), ('Fred', 'MON', 882.45),
    ('Rita', 'THU', 734.527), ('Rita', 'MON', 6011.20), ('Fred', 'FRI', 389.12),
    ('Fred', 'THU', 893.45), ('Mark', 'WED', 2900.13), ('Mark', 'MON', 610.45),
    ('Fred', 'FRI', 45.69), ('Rita', 'FRI', 1092.35), ('Mark', 'MON', 12.56);

SELECT * FROM weekly_sales
PIVOT (SUM(amount) FOR day IN ('MON', 'TUE', 'WED', 'THU', 'FRI'));

-- Exercise 12: average sales, days as rows, names as columns
SELECT * FROM weekly_sales
PIVOT (AVG(amount) FOR name IN ('Fred', 'Mark', 'Rita'));

-- ---------------------------------------------------------
-- Step 10: Subqueries
-- ---------------------------------------------------------
USE SCHEMA SNOWFLAKE_SAMPLE_DATA.TPCH_SF1;

SELECT o_custkey, SUM(o_totalprice) FROM orders
WHERE o_custkey IN (1, 7, 10)
GROUP BY o_custkey;

-- Exercise 13: orders from customers in Saudi Arabia
SELECT *
FROM orders
WHERE o_custkey IN (
    SELECT c_custkey
    FROM customer
    WHERE c_nationkey = (
        SELECT n_nationkey FROM nation WHERE n_name = 'SAUDI ARABIA'
    )
);

-- Exercise 14: lineitem for status P, custkey 4
SELECT *
FROM lineitem
WHERE l_orderkey IN (
    SELECT o_orderkey
    FROM orders
    WHERE o_orderstatus = 'P'
    AND o_custkey = 4
);

-- Exercise 15: lineitem priced above the lowest price in my_orders
SELECT *
FROM lineitem
WHERE l_extendedprice > (
    SELECT MIN(price) FROM JAGUAR_DB.PUBLIC.my_orders
);

-- ---------------------------------------------------------
-- Step 11: Cleanup
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
