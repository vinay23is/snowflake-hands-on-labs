# Snowflake Cheat Sheet

A quick-lookup reference for syntax covered across these labs. For explanations of *why* something works, see the relevant lab doc — this page is intentionally terse.

## Session Context

```sql
USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
USE DATABASE JAGUAR_DB;
USE SCHEMA PUBLIC;

SELECT CURRENT_USER(), CURRENT_ROLE(), CURRENT_WAREHOUSE(),
    CURRENT_DATABASE(), CURRENT_SCHEMA();
```

## Warehouses

```sql
CREATE WAREHOUSE my_wh
    WAREHOUSE_SIZE = XSmall
    INITIALLY_SUSPENDED = TRUE
    AUTO_SUSPEND = 300
    AUTO_RESUME = TRUE
    MIN_CLUSTER_COUNT = 1
    MAX_CLUSTER_COUNT = 1;

ALTER WAREHOUSE my_wh SET WAREHOUSE_SIZE = Medium;
ALTER WAREHOUSE my_wh SUSPEND;
ALTER WAREHOUSE my_wh RESUME;
DROP WAREHOUSE my_wh;

SHOW WAREHOUSES;
SHOW WAREHOUSES LIKE 'MY%';
```

## Databases

```sql
CREATE DATABASE my_db;
CREATE DATABASE IF NOT EXISTS my_db;
DROP DATABASE my_db;
SHOW DATABASES;
```

## Schemas

```sql
CREATE SCHEMA my_db.my_schema;
DROP SCHEMA my_db.my_schema;
SHOW SCHEMAS IN DATABASE my_db;
```

## Tables

```sql
CREATE TABLE t (id INT, name VARCHAR(20));
CREATE TEMPORARY TABLE t_tmp (id INT);
CREATE TRANSIENT TABLE t_trans (id INT);

CREATE TABLE t2 AS SELECT * FROM t;         -- copies data
CREATE TABLE t3 LIKE t;                     -- structure only, no data

ALTER TABLE t ADD COLUMN comments STRING;
ALTER TABLE t MODIFY COLUMN comments SET DATA TYPE VARCHAR(1000);
ALTER TABLE t DROP COLUMN comments;
ALTER TABLE t RENAME TO t_renamed;

TRUNCATE TABLE t;      -- removes all rows, keeps structure
DROP TABLE t;

SHOW TABLES;
SHOW TABLES HISTORY;   -- includes dropped tables (dropped_on populated)
DESCRIBE TABLE t;
```

## Views

```sql
CREATE VIEW v AS SELECT * FROM t;
CREATE SECURE VIEW v_secure AS SELECT * FROM t;
CREATE MATERIALIZED VIEW v_mat AS SELECT * FROM t;  -- Enterprise Edition+
DROP VIEW v;
DROP MATERIALIZED VIEW v_mat;
SHOW VIEWS;
```

## Data Loading

```sql
CREATE FILE FORMAT my_format
    TYPE = CSV
    FIELD_DELIMITER = ','
    SKIP_HEADER = 1
    COMPRESSION = AUTO
    ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE;

COPY INTO my_table
FROM @my_stage
FILES = ('file1.csv')
FILE_FORMAT = (FORMAT_NAME = my_format);

COPY INTO @my_stage FROM my_table
FILE_FORMAT = (FORMAT_NAME = my_format);          -- unload

COPY INTO @my_stage FROM (SELECT * FROM my_table); -- unload a query result
```

## Stages

```sql
CREATE STAGE my_stage FILE_FORMAT = my_format;

LIST @my_stage;
LIST @%my_table;              -- a table's automatic table stage

REMOVE @my_stage;
DROP STAGE my_stage;

-- SnowSQL only:
PUT file:///local/path/file.csv @my_stage AUTO_COMPRESS = TRUE;
GET @my_stage file:///local/path/;
```

## File Formats

```sql
SHOW FILE FORMATS;
DESCRIBE FILE FORMAT my_format;
DROP FILE FORMAT my_format;
```

## Roles and Grants

```sql
USE ROLE SECURITYADMIN;
CREATE ROLE my_role;
GRANT ROLE my_role TO ROLE SYSADMIN;
GRANT ROLE my_role TO USER my_user;
GRANT ROLE child_role TO ROLE parent_role;   -- role hierarchy
DROP ROLE my_role;

USE ROLE SYSADMIN;
GRANT USAGE ON WAREHOUSE my_wh TO ROLE my_role;
GRANT USAGE ON DATABASE my_db TO ROLE my_role;
GRANT USAGE ON SCHEMA my_db.my_schema TO ROLE my_role;
GRANT SELECT ON TABLE my_db.my_schema.my_table TO ROLE my_role;
GRANT CREATE TABLE ON SCHEMA my_db.my_schema TO ROLE my_role;

SHOW GRANTS TO ROLE my_role;
SHOW GRANTS TO USER my_user;
SHOW GRANTS ON TABLE my_db.my_schema.my_table;
```

## JSON / Semi-Structured Data

```sql
SELECT PARSE_JSON('{"a": 1}');

SELECT v:field.nested[0]::VARCHAR AS value       -- colon notation + cast
FROM my_table;

SELECT v:field."hyphenated-key" FROM my_table;   -- quote hyphenated keys

SELECT key, value FROM my_table t, LATERAL FLATTEN(input => t.v);

SELECT f.value:subfield::NUMBER
FROM my_table t, LATERAL FLATTEN(input => t.v:array_field) f;
```

## Streams and Tasks

```sql
CREATE TASK my_task
    WAREHOUSE = my_wh
    SCHEDULE = 'USING CRON 0 * * * * UTC'
AS
    INSERT INTO target SELECT * FROM source;

CREATE TASK child_task
    WAREHOUSE = my_wh
    AFTER my_task
AS
    CALL some_procedure();

ALTER TASK my_task RESUME;
ALTER TASK my_task SUSPEND;
SELECT SYSTEM$TASK_DEPENDENTS_ENABLE('my_task');  -- resume a whole tree

SHOW TASKS;
DESCRIBE TASK my_task;
SELECT * FROM TABLE(INFORMATION_SCHEMA.TASK_HISTORY());
```

## Time Travel

```sql
SELECT * FROM my_table AT (TIMESTAMP => '2024-01-01 00:00:00'::TIMESTAMP);
SELECT * FROM my_table BEFORE (STATEMENT => '<query_id>');
SELECT * FROM my_table AT (OFFSET => -3600);   -- seconds before now

CREATE TABLE restored CLONE my_table BEFORE (STATEMENT => '<query_id>');

DROP TABLE my_table;
UNDROP TABLE my_table;

SHOW TABLES HISTORY;
```

## Cloning

```sql
CREATE TABLE t_clone CLONE t;
CREATE DATABASE db_clone CLONE my_db;
CREATE SCHEMA schema_clone CLONE my_db.my_schema;
```

## Functions and Procedures

```sql
CREATE FUNCTION my_func(x NUMBER)
    RETURNS NUMBER
    AS $$ x * 2 $$;

CREATE FUNCTION my_js_func(x DOUBLE)
    RETURNS DOUBLE
    LANGUAGE javascript
    AS $$ return X * 2; $$;

CREATE PROCEDURE my_proc(x STRING)
    RETURNS STRING
    LANGUAGE javascript
    AS $$ return 'done'; $$;

CALL my_proc('input');
SHOW FUNCTIONS;
SHOW PROCEDURES;
```

## SHOW Commands

```sql
SHOW WAREHOUSES;
SHOW DATABASES;
SHOW SCHEMAS;
SHOW TABLES;
SHOW VIEWS;
SHOW STAGES;
SHOW FILE FORMATS;
SHOW TASKS;
SHOW ROLES;
SHOW GRANTS TO ROLE <role>;
SHOW PARAMETERS IN SESSION;
```

## DESCRIBE Commands

```sql
DESCRIBE TABLE t;
DESCRIBE VIEW v;
DESCRIBE STAGE s;
DESCRIBE FILE FORMAT f;
DESCRIBE TASK t;
DESCRIBE WAREHOUSE w;
DESCRIBE RESULT LAST_QUERY_ID();
```

## Troubleshooting Commands

```sql
SELECT CURRENT_DATABASE(), CURRENT_SCHEMA(), CURRENT_ROLE(), CURRENT_WAREHOUSE();

SHOW WAREHOUSES;                       -- confirm a warehouse exists/its state
SHOW GRANTS TO ROLE <role>;             -- confirm privileges
SHOW TABLES HISTORY;                    -- find a dropped object to UNDROP

SELECT * FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()));  -- re-inspect last result

EXPLAIN <query>;                        -- see the planned execution
```

See [`docs/troubleshooting.md`](troubleshooting.md) for explanations of common errors.
