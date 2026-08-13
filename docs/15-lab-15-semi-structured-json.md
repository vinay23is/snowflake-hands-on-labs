# Lab 15 — Explore Semi-Structured JSON Data

## What This Lab Teaches

Snowflake's native support for semi-structured data: the `VARIANT` type, colon-notation field access, casting `VARIANT` values to concrete SQL types, and `FLATTEN`/`LATERAL` for exploding nested arrays into rows. You'll work with historical-weather-station-shaped JSON throughout.

> By the end of this lab, you should be able to load and query JSON stored in a `VARIANT` column, extract nested fields with colon notation, cast `VARIANT` values to native types, and use `LATERAL FLATTEN` to turn a JSON array into one row per element.

## Concepts Before You Start

**`VARIANT`.** A single Snowflake column type that can hold any semi-structured value — a JSON object, array, string, number, or null — without a fixed schema. You query into it with colon (`:`) notation instead of a plain column reference.

**`OBJECT` and `ARRAY`.** Conceptually, a JSON object maps to Snowflake's `OBJECT` type and a JSON array to `ARRAY` — both are really just `VARIANT` under the hood with different shapes. `PARSE_JSON('...')` turns a JSON-formatted string into an actual `VARIANT` value Snowflake can traverse.

**Colon notation.** `v:station.name` reaches into a `VARIANT` column named `v`, into its `station` field, then that field's `name` field. `v:data.observations[0].dt` adds an array index — `[0]` is the first element of the `observations` array. A field name containing a hyphen (like `dew-point`) needs double quotes: `v:data.observations[0].air."dew-point"`, because unquoted, Snowflake would try to parse the hyphen as a minus-sign expression rather than part of an identifier.

**Casting out of `VARIANT`.** Every value extracted via colon notation is still typed as `VARIANT` until you cast it (`::VARCHAR`, `::NUMBER(8,4)`, `::DATE`, etc.). Uncast `VARIANT` string values print with surrounding double quotes in query results — a visual tell that you're still looking at a `VARIANT`, not a native `VARCHAR`.

**`FLATTEN` and `LATERAL`.** `FLATTEN` is a table function that takes an array (or object) and returns one row per element. `LATERAL` lets that per-row table function reference columns from the *same* `FROM` clause row it's flattening — this is what makes `LATERAL FLATTEN(input => w.v)` work: each outer row's `v` column feeds its own independent `FLATTEN` call.

## Objects Used in This Lab

```text
Role:      SYSADMIN
Warehouse: JAGUAR_WH
Tables:    isd_2019_total, isd_2019_daily (both VARIANT-based, this repository's substitute data)
Data file: data/json/sample_weather.json
```

## Environment Note — Substitute Weather Dataset

The original lab queries `TRAINING_DB.WEATHER.isd_2019_total` and `TRAINING_DB.WEATHER.isd_2019_daily` — real historical weather-station data the instructor pre-loaded, at a scale (full year, many global stations) that isn't practical to bundle in this repository and isn't available outside the classroom account regardless. This repository provides [`data/json/sample_weather.json`](../data/json/sample_weather.json): 48 synthetic records across 8 stations (France, Germany, Japan, and the US) and 6 dates in August 2019, matching the **same JSON shape** the original lab's queries expect (`station.name`, `station.country`, `station.elev`, and a `data.observations` array of `{dt, air: {temp, dew-point, temp-quality-code}, wind: {speed-rate}}` objects, 3 observations per station-day). Every query below runs unmodified against this substitute — only the underlying numbers will differ from what the original classroom saw, and are not meaningful as real weather measurements.

For simplicity, this repository loads the identical file into both `isd_2019_total` and `isd_2019_daily`, since the JSON shape supports both the original lab's "single observation" queries (`observations[0]`) and its "flatten the whole array" queries against the same records.

## Step 1 — Load the Substitute Dataset

```sql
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
-- SnowSQL:   PUT file:///path/to/data/json/sample_weather.json @weather_stage AUTO_COMPRESS=TRUE;
-- Snowsight: Data -> Databases -> JAGUAR_DB -> WEATHER -> Stages -> weather_stage -> + Files

COPY INTO isd_2019_total (v)
FROM @weather_stage/sample_weather.json.gz
FILE_FORMAT = (FORMAT_NAME = WEATHER_JSON_FORMAT);

-- isd_2019_daily also carries a plain TIMESTAMP column (t) alongside the
-- VARIANT, matching the two-column shape the original lab's DESCRIBE TABLE
-- step calls out (V variant, T timestamp).
INSERT INTO isd_2019_daily (v, t)
SELECT v, TO_TIMESTAMP_NTZ(v:data.observations[0].dt::STRING)
FROM isd_2019_total;

SELECT COUNT(*) FROM isd_2019_total;  -- Expect 48
SELECT COUNT(*) FROM isd_2019_daily;  -- Expect 48
```

## Step 2 — Review the Data's Shape

```sql
DESCRIBE TABLE isd_2019_total;
```

**Expected result:** a single `V` column of type `VARIANT` — everything about each reading (station metadata and every observation) lives inside that one column.

```sql
SELECT * FROM isd_2019_total LIMIT 10;
```

Click into a row's `V` value in Snowsight's results grid to open the Details pane and browse the nested JSON structure interactively before writing any colon-notation SQL against it.

## Step 3 — Extract the First Observation with FLATTEN

```sql
SELECT v, key, value FROM isd_2019_total w,
LATERAL FLATTEN(input => w.v)
LIMIT 10;
```

This flattens the **top level** of each `v` object — so `key` will be `'station'` or `'data'` and `value` will be the entire nested sub-object under that key, one row per top-level key per source row. This is a shallow flatten, useful for seeing what top-level keys exist, but not yet reaching into the `observations` array (Step 6 does that).

## Step 4 — Colon Notation and Casting

```sql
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
```

**Expected result:** `DESCRIBE RESULT` shows every column typed as `VARIANT` — even though you extracted specific fields, they haven't been cast to native types yet. Look closely at the `station` column in the previous query's output: the value is wrapped in double quotes (e.g. `"Paris-Orly"`) — a visual signal it's still `VARIANT`, not `VARCHAR`.

```sql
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
```

**Expected result:** now `DESCRIBE RESULT` shows the real target types, and the `station`/`country` values print without surrounding quotes. Note `v:data:observations[0]` (colon before `observations`) is equivalent to `v:data.observations[0]` (dot before `observations`) — Snowflake accepts both `.` and `:` as path separators after the first colon; this repository prefers `.` for readability, matching the rest of the lab.

## Step 5 — Filter and Aggregate on Extracted Fields

```sql
SELECT v:station.name::VARCHAR AS station,
    v:station.country::VARCHAR AS country,
    v:data.observations[0].air.temp::NUMBER(38,1) AS temp_celsius
FROM isd_2019_total
WHERE country = 'FR';
```

**Note:** this only works because `country` is the *alias* you defined for `v:station.country::VARCHAR` earlier in the same `SELECT` list — Snowflake allows referencing an output alias in the `WHERE` clause here specifically because it's resolving the whole statement together; if this ever fails in a more complex query, fall back to repeating the full expression in `WHERE`.

```sql
SELECT v:station.name::VARCHAR AS station,
    v:station.country::VARCHAR AS country,
    v:data.observations[0].air.temp::NUMBER(38,1) AS temp_celsius
FROM isd_2019_total
WHERE country = 'FR'
AND v:data.observations[0].air."temp-quality-code" = '1';
```

`temp-quality-code` models a real-world pattern from weather station networks: a `'1'` marks a reading that passed quality control, while other codes (`'9'` in this dataset) mark readings that should be excluded from serious analysis. Filtering on it before aggregating avoids letting bad sensor readings skew your results — the kind of data-quality filter you'll see constantly in real telemetry/IoT datasets.

```sql
SELECT v:data.observations[0].air.temp::NUMBER(38,1) AS temp_celsius,
    v:data.observations[0].dt::DATE AS date
FROM isd_2019_total
WHERE date >= TO_DATE('2019-08-14') AND date <= TO_DATE('2019-08-21')
AND v:data.observations[0].air."temp-quality-code" = '1'
ORDER BY date;
```

## Step 6 — Highest Temperatures per Station Over a Date Range

```sql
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
```

`Fahrenheit = Celsius * 9/5 + 32` — a plain arithmetic expression works fine directly on an aggregate function's result, no extra casting required since `MAX()` already returns a numeric value once applied to the numeric `.air.temp` field.

## Step 7 — Flatten the Full Observations Array

```sql
SELECT * FROM isd_2019_daily
LIMIT 10;
```

Click into a `V` value to see the full nested structure again — note the `data` key (holding the `observations` array) and `station` key.

```sql
SELECT t, v:station.name, v AS variant
FROM isd_2019_daily
LIMIT 10;
```

```sql
SELECT weather.t AS date,
    weather.v:station.name::VARCHAR AS station,
    weather.v:station.country::VARCHAR AS country,
    observations.value:air.temp::NUMBER(38,1) AS temp_celsius,
    observations.value:dt::TIMESTAMP_NTZ AS time
FROM isd_2019_daily weather,
LATERAL FLATTEN(input => v:data.observations) observations
LIMIT 100;
```

**Expected result:** `date`, `station`, and `country` repeat across several consecutive rows, while `temp_celsius` and `time` change every row. This is exactly what `LATERAL FLATTEN` does: each source row (one station-day) explodes into as many output rows as there are elements in its `observations` array (3, in this dataset) — the columns pulled from *outside* the array (`t`, `station`, `country`) are simply repeated on every exploded row, since they belong to the row being flattened, not to the array itself. The number of times a given `date`/`station`/`country` combination repeats tells you exactly how many observations were in that row's array — 3, in this dataset, on every row.

## Step 8 — Aggregate Across the Flattened Array

```sql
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
```

This combines everything from the lab: `LATERAL FLATTEN` explodes the array first, then the quality-code filter removes bad readings, then `GROUP BY` aggregates the *remaining* observations per station-day — computing real per-day statistics across all 3 intraday readings instead of looking at just the first one, unlike every query in Steps 4–6.

## Step 9 — Cleanup

```sql
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

## Common Errors and Fixes

### `SQL compilation error: syntax error line 1 at position ... unexpected '-'`

You referenced a hyphenated field (`dew-point`, `temp-quality-code`, `speed-rate`) without double quotes. Snowflake parses `v:data.observations[0].air.dew-point` as *subtract `point` from `dew`* rather than as a single field name — always quote hyphenated JSON keys: `v:data.observations[0].air."dew-point"`.

### Extracted values print with surrounding quotes even after your query "should" have cast them

Check that the `::TYPE` cast is actually attached to the specific colon-notation expression, not accidentally applied to something else in the same line — a misplaced cast is a common copy-paste mistake in long colon-notation chains.

### `Numeric value '...' is not recognized`

Usually means you're casting a `VARIANT` to a numeric type, but the underlying value isn't actually numeric-looking JSON (e.g., it's `null`, or you flattened the wrong array level and grabbed an object instead of a leaf value). Run the un-cast version of the same expression first to see exactly what's there before adding the cast.

### `LATERAL FLATTEN` returns far fewer or far more rows than expected

Double-check what you're flattening — `input => v:data.observations` (the array) versus `input => v` (the whole object, which flattens only its top-level keys, as in Step 3) produce very different row counts. Match the `input =>` target to what you actually want exploded.

## Why This Matters in the Real World

Loading raw JSON straight into a `VARIANT` column and querying it directly — without a rigid upfront schema — is how Snowflake handles the "schema-on-read" side of modern data pipelines: event logs, API responses, IoT telemetry, and nested application data all land this way before (optionally) being flattened into strongly-typed tables downstream. `LATERAL FLATTEN` combined with a data-quality filter, exactly as in Step 8, is the standard shape of a "bronze to silver" transformation in a modern ELT pipeline.

## Lab Completion Checklist

- [ ] Substitute weather dataset loaded into `isd_2019_total` and `isd_2019_daily`
- [ ] `DESCRIBE TABLE` used to confirm the `VARIANT` column shape
- [ ] Colon notation used to extract nested fields, both uncast and cast
- [ ] Hyphenated field names correctly quoted
- [ ] Data-quality filter (`temp-quality-code = '1'`) applied before aggregating
- [ ] `LATERAL FLATTEN` used to explode the full `observations` array
- [ ] Aggregate statistics computed across all flattened observations per station-day
- [ ] Warehouse suspended

## What You Should Remember

- `VARIANT` holds any semi-structured shape; colon notation (`v:field.nested[0]`) navigates into it.
- Every colon-notation extraction stays `VARIANT` typed until explicitly cast — cast before comparing, sorting, or doing arithmetic that expects a native type.
- Hyphenated JSON keys must be double-quoted in colon notation.
- `LATERAL FLATTEN(input => <array>)` explodes an array into one row per element; non-array columns from the source row repeat across every exploded row.
- Always check quality/validity flags in real sensor-style JSON data before aggregating.
