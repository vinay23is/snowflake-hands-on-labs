-- =========================================================
-- Lab 04 - Explore Snowsight
-- See docs/04-lab-04-explore-snowsight.md for full explanations.
-- =========================================================

-- ---------------------------------------------------------
-- Step 0: Load the substitute MEMBERS dataset
-- (Original lab used a pre-loaded SnowBearAir_DB.MODELED.MEMBERS
--  table that does not exist outside the classroom account.)
-- ---------------------------------------------------------
USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
CREATE SCHEMA IF NOT EXISTS JAGUAR_DB.MODELED;
USE SCHEMA JAGUAR_DB.MODELED;

CREATE OR REPLACE FILE FORMAT MEMBERS_CSV_FORMAT
    TYPE = CSV
    SKIP_HEADER = 1
    FIELD_OPTIONALLY_ENCLOSED_BY = '"';

CREATE OR REPLACE TABLE MEMBERS (
    member_id      INT,
    firstname      VARCHAR(30),
    lastname       VARCHAR(30),
    age            INT,
    city           VARCHAR(30),
    state          VARCHAR(2),
    started_date   DATE,
    points_balance INT
);

CREATE OR REPLACE STAGE members_stage
    FILE_FORMAT = MEMBERS_CSV_FORMAT;

-- Upload data/csv/members.csv to @members_stage before running COPY INTO.
-- SnowSQL:   PUT file:///path/to/data/csv/members.csv @members_stage AUTO_COMPRESS=TRUE;
-- Snowsight: Data -> Databases -> JAGUAR_DB -> MODELED -> Stages -> members_stage -> + Files

COPY INTO MEMBERS
FROM @members_stage/members.csv.gz
FILE_FORMAT = (FORMAT_NAME = MEMBERS_CSV_FORMAT);

SELECT COUNT(*) FROM MEMBERS;  -- Expect 40

-- ---------------------------------------------------------
-- Step 2: Basic query with auto-complete practice
-- ---------------------------------------------------------
SELECT * FROM MODELED.MEMBERS M;

SELECT M.member_id, M.firstname, M.lastname FROM MODELED.members M;

-- ---------------------------------------------------------
-- Step 6: Aggregation query for charting
-- ---------------------------------------------------------
SELECT m.age,
    COUNT(*) AS member_cnt,
    SUM(points_balance) AS points_sum,
    (points_sum / member_cnt)::INTEGER AS member_avg
FROM MODELED.MEMBERS M
GROUP BY 1;

-- ---------------------------------------------------------
-- Step 8: Shareable worksheet query
-- ---------------------------------------------------------
SELECT member_id, points_balance
FROM MODELED.MEMBERS
LIMIT 10;

-- ---------------------------------------------------------
-- Step 9: Bind-variable filter query (renders a Date Range widget)
-- ---------------------------------------------------------
SELECT m.firstname, m.lastname, m.points_balance, m.started_date
FROM MODELED.MEMBERS m
WHERE m.started_date = :daterange;

-- ---------------------------------------------------------
-- Step 11: Non-aggregated query for charting
-- ---------------------------------------------------------
SELECT
    (m.firstname || ' ' || m.lastname) AS Name,
    m.age,
    m.state,
    m.city,
    m.started_date,
    m.points_balance
FROM MODELED.MEMBERS m;

-- ---------------------------------------------------------
-- Step 15: Cleanup
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
