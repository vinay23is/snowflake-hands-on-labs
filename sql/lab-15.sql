-- =========================================================
-- Lab 15 - Explore Semi-Structured JSON Data
-- See docs/15-lab-15-semi-structured-json.md for full explanations.
-- Data file used: data/json/sample_weather.json
-- =========================================================

-- ---------------------------------------------------------
-- Step 1: Load the substitute weather dataset
-- (Original lab used TRAINING_DB.WEATHER, classroom-only data.)
-- ---------------------------------------------------------
USE ROLE SYSADMIN;
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH
    WAREHOUSE_SIZE = XSmall
    INITIALLY_SUSPENDED = TRUE
    AUTO_SUSPEND = 300;
USE WAREHOUSE JAGUAR_WH;

CREATE DATABASE IF NOT EXISTS JAGUAR_DB;
CREATE SCHEMA IF NOT EXISTS JAGUAR_DB.WEATHER;
USE SCHEMA JAGUAR_DB.WEATHER;

CREATE OR REPLACE FILE FORMAT WEATHER_JSON_FORMAT
    TYPE = JSON;

CREATE OR REPLACE TABLE isd_2019_total (v VARIANT);
CREATE OR REPLACE TABLE isd_2019_daily (v VARIANT, t TIMESTAMP_NTZ);

CREATE OR REPLACE STAGE weather_stage
    FILE_FORMAT = WEATHER_JSON_FORMAT;

-- Upload data/json/sample_weather.json to @weather_stage before COPY INTO.
-- SnowSQL: PUT file:///path/to/data/json/sample_weather.json @weather_stage AUTO_COMPRESS=TRUE;

COPY INTO isd_2019_total (v)
FROM @weather_stage/sample_weather.json.gz
FILE_FORMAT = (FORMAT_NAME = WEATHER_JSON_FORMAT);

INSERT INTO isd_2019_daily (v, t)
SELECT v, TO_TIMESTAMP_NTZ(v:data.observations[0].dt::STRING)
FROM isd_2019_total;

SELECT COUNT(*) FROM isd_2019_total;  -- Expect 48
SELECT COUNT(*) FROM isd_2019_daily;  -- Expect 48

-- ---------------------------------------------------------
-- Step 2: Review the data's shape
-- ---------------------------------------------------------
DESCRIBE TABLE isd_2019_total;

SELECT * FROM isd_2019_total LIMIT 10;

-- ---------------------------------------------------------
-- Step 3: Shallow flatten (top-level keys)
-- ---------------------------------------------------------
SELECT v, key, value FROM isd_2019_total w,
LATERAL FLATTEN(input => w.v)
LIMIT 10;

-- ---------------------------------------------------------
-- Step 4: Colon notation, uncast then cast
-- ---------------------------------------------------------
SELECT v:data.observations[0].dt AS time,
    v:station.name AS station,
    v:station.country AS country,
    v:station.elev AS elevation,
    v:data.observations[0].air.temp AS temp_celsius,
    v:data.observations[0].air."dew-point" AS dew_point,
    v:data.observations[0].wind."speed-rate" AS wind_speed
FROM isd_2019_total
LIMIT 10;

DESCRIBE RESULT LAST_QUERY_ID();

SELECT v:data:observations[0].dt::DATETIME AS time,
    v:station.name::VARCHAR AS station,
    v:station.country::VARCHAR AS country,
    v:station.elev::NUMBER(8,4) AS elevation,
    v:data.observations[0].air.temp::NUMBER(8,4) AS temp_celsius,
    v:data.observations[0].air."dew-point"::NUMBER(8,4) AS dew_point,
    v:data.observations[0].wind."speed-rate"::NUMBER AS wind_speed
FROM isd_2019_total
LIMIT 10;

DESCRIBE RESULT LAST_QUERY_ID();

-- ---------------------------------------------------------
-- Step 5: Filter and aggregate on extracted fields
-- ---------------------------------------------------------
SELECT v:station.name::VARCHAR AS station,
    v:station.country::VARCHAR AS country,
    v:data.observations[0].air.temp::NUMBER(38,1) AS temp_celsius
FROM isd_2019_total
WHERE country = 'FR';

SELECT v:station.name::VARCHAR AS station,
    v:station.country::VARCHAR AS country,
    v:data.observations[0].air.temp::NUMBER(38,1) AS temp_celsius
FROM isd_2019_total
WHERE country = 'FR'
AND v:data.observations[0].air."temp-quality-code" = '1';

SELECT v:data.observations[0].air.temp::NUMBER(38,1) AS temp_celsius,
    v:data.observations[0].dt::DATE AS date
FROM isd_2019_total
WHERE date >= TO_DATE('2019-08-14') AND date <= TO_DATE('2019-08-21')
AND v:data.observations[0].air."temp-quality-code" = '1'
ORDER BY date;

-- ---------------------------------------------------------
-- Step 6: Highest temperatures per station over a date range
-- ---------------------------------------------------------
SELECT v:station.country::VARCHAR AS country,
    v:station.name::VARCHAR AS station,
    MAX(v:data.observations[0].air.temp)::NUMBER(38,1) AS max_celsius
FROM isd_2019_total
WHERE v:data.observations[0].dt::DATE >= TO_DATE('2019-08-14')
AND v:data.observations[0].dt::DATE <= TO_DATE('2019-08-16')
AND v:data.observations[0].air."temp-quality-code" = '1'
GROUP BY country, station;

SELECT v:station.country::VARCHAR AS country,
    v:station.name::VARCHAR AS station,
    MAX(v:data.observations[0].air.temp) AS max_celsius,
    (MAX(v:data.observations[0].air.temp) * 9 / 5 + 32) AS max_fahrenheit
FROM isd_2019_total
WHERE v:data.observations[0].dt::DATE >= TO_DATE('2019-08-14')
AND v:data.observations[0].dt::DATE <= TO_DATE('2019-08-16')
AND v:data.observations[0].air."temp-quality-code" = '1'
GROUP BY country, station;

-- ---------------------------------------------------------
-- Step 7: Flatten the full observations array
-- ---------------------------------------------------------
SELECT * FROM isd_2019_daily
LIMIT 10;

SELECT t, v:station.name, v AS variant
FROM isd_2019_daily
LIMIT 10;

SELECT weather.t AS date,
    weather.v:station.name::VARCHAR AS station,
    weather.v:station.country::VARCHAR AS country,
    observations.value:air.temp::NUMBER(38,1) AS temp_celsius,
    observations.value:dt::TIMESTAMP_NTZ AS time
FROM isd_2019_daily weather,
LATERAL FLATTEN(input => v:data.observations) observations
LIMIT 100;

-- ---------------------------------------------------------
-- Step 8: Aggregate across the flattened array
-- ---------------------------------------------------------
SELECT weather.t AS date,
    weather.v:station.name::VARCHAR AS station,
    weather.v:station.country::VARCHAR AS country,
    AVG(observations.value:air.temp)::NUMBER(38,1) AS avg_temp_c,
    MIN(observations.value:air.temp) AS min_temp_c,
    MAX(observations.value:air.temp) AS max_temp_c,
    (AVG(observations.value:air.temp) * 9 / 5 + 32)::NUMBER(38,1) AS avg_temp_f,
    (MIN(observations.value:air.temp) * 9 / 5 + 32) AS min_temp_f,
    (MAX(observations.value:air.temp) * 9 / 5 + 32) AS max_temp_f
FROM isd_2019_daily weather,
LATERAL FLATTEN(input => v:data.observations) observations
WHERE observations.value:air."temp-quality-code" = '1'
AND date >= TO_DATE('2019-08-14') AND date <= TO_DATE('2019-08-21')
GROUP BY country, date, station;

-- ---------------------------------------------------------
-- Step 9: Cleanup
-- ---------------------------------------------------------
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
