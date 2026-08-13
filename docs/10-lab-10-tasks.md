# Lab 10 — Introduction to Tasks

## What This Lab Teaches

You'll build a **task tree**: four scheduled/chained tasks that simulate a monthly reporting pipeline, running once a minute instead of once a month so you can watch it work in real time. The scenario computes average order-to-ship time per month, one month at a time, and automatically stops itself after enough iterations.

> By the end of this lab, you should understand how a task's `SCHEDULE` and `AFTER` clauses control when it runs, how to build a dependent chain of tasks, how to start/stop a task tree safely, and how to monitor task execution history.

## Concepts Before You Start

**What a task is.** A Snowflake task runs a single SQL statement (often a call to a stored procedure) on a schedule, or immediately after another task finishes. Tasks require a warehouse to execute against, just like any other SQL — so a task left running unnecessarily burns compute exactly like a forgotten query would.

**Scheduling model:**

```text
SOURCE TABLE(S)
     |
     v
   TASK 1  (runs on a SCHEDULE — e.g., every minute, or a cron expression)
     |
     v
   TASK 2  (runs AFTER Task 1 completes — no schedule of its own)
     |
     v
   TASK 3  (runs AFTER Task 2)
     |
     v
TARGET TABLE(S)
```

Only the "root" task in a tree has a `SCHEDULE`. Every other task in the tree is defined with `AFTER <parent_task_name>`, which chains it to run immediately once its parent completes successfully. Starting the root task with its scheduling enabled (via `SYSTEM$TASK_DEPENDENTS_ENABLE`, or individually with `ALTER TASK ... RESUME`) is what actually puts the tree into motion — a newly created task is suspended by default.

**Tasks are not free to leave running.** A scheduled task fires on its schedule indefinitely until suspended or dropped, consuming a warehouse resume + query on every fire. This is why the lab builds in a fourth "stop" task specifically to suspend everything automatically after 10 iterations, rather than relying on a human to remember.

## Objects Used in This Lab

```text
Role:      SYSADMIN
Warehouse: JAGUAR_WH
Database:  JAGUAR_DB
Schema:    JAGUAR_DB.JAGUAR_TASKS_SCHEMA (new in this lab)
Tables:    AVG_SHIPPING_IN_DAYS, SHIPPING_BY_DATE, year_month
Procedure: stop_tasks()
Tasks:     insert_shipping_by_date_rows, average_monthly_shipping,
           increment_year_month, stop_tasks
Reference: SNOWFLAKE_SAMPLE_DATA.TPCH_SF1 (ORDERS, LINEITEM)
```

## Environment Note

The original lab reads from `TRAINING_DB.TPCH_SF1.ORDERS`/`LINEITEM` — a classroom-provided copy of TPC-H data. This repository substitutes `SNOWFLAKE_SAMPLE_DATA.TPCH_SF1`, Snowflake's built-in copy with the identical schema, so the SQL below is a drop-in equivalent.

## Step 1 — Set the Context

```sql
USE ROLE SYSADMIN;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
USE WAREHOUSE JAGUAR_WH;
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = xsmall;
USE DATABASE JAGUAR_DB;
CREATE SCHEMA IF NOT EXISTS JAGUAR_TASKS_SCHEMA;
USE SCHEMA JAGUAR_TASKS_SCHEMA;
```

## Step 2 — Create the Tables

```sql
CREATE OR REPLACE TABLE AVG_SHIPPING_IN_DAYS (
    yr INTEGER, mon INTEGER, avg_shipping_days DECIMAL(18,2)
);

CREATE OR REPLACE TABLE SHIPPING_BY_DATE (
    orderdate DATE, shipdate DATE, daystoship DECIMAL(18,2)
);

CREATE OR REPLACE TABLE year_month (
    id INTEGER AUTOINCREMENT(1,1), yr INTEGER, mon INTEGER
);

INSERT INTO year_month(yr, mon) VALUES (1992, 1);

SELECT * FROM year_month;
```

`year_month` is the "cursor" table this whole pipeline pivots on: each task looks up the most recently inserted `(yr, mon)` pair to know which month of data to process next.

## Step 3 — Create the Task Tree

```sql
CREATE OR REPLACE TASK insert_shipping_by_date_rows
    WAREHOUSE = 'JAGUAR_WH'
    SCHEDULE = 'USING CRON 0-59 0-23 * * * America/Chicago'
AS
    INSERT INTO JAGUAR_DB.JAGUAR_TASKS_SCHEMA.SHIPPING_BY_DATE (ORDERDATE, SHIPDATE, DAYSTOSHIP)
    SELECT
        O_ORDERDATE,
        L_SHIPDATE,
        L_SHIPDATE - O_ORDERDATE AS FULFILL_DATE
    FROM
        SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS O
        LEFT JOIN SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.LINEITEM L ON O.O_ORDERKEY = L.L_ORDERKEY
    WHERE
        YEAR(O_ORDERDATE) = (SELECT yr FROM JAGUAR_DB.JAGUAR_TASKS_SCHEMA.year_month WHERE ID = (SELECT MAX(ID) FROM year_month))
        AND
        MONTH(O_ORDERDATE) = (SELECT mon FROM JAGUAR_DB.JAGUAR_TASKS_SCHEMA.year_month WHERE ID = (SELECT MAX(ID) FROM year_month));
```

`SCHEDULE = 'USING CRON 0-59 0-23 * * * America/Chicago'` means "every minute of every hour" — deliberately aggressive for this lab so you can watch the tree run in minutes instead of waiting a month between real firings. The `WHERE` clause filters `ORDERS` down to whichever year/month `year_month`'s most recent row currently points at.

```sql
CREATE OR REPLACE TASK average_monthly_shipping
    WAREHOUSE = 'JAGUAR_WH'
    AFTER insert_shipping_by_date_rows
AS
    INSERT INTO JAGUAR_DB.JAGUAR_TASKS_SCHEMA.AVG_SHIPPING_IN_DAYS(yr, mon, avg_shipping_days)
    SELECT
        YEAR(orderdate) AS yr,
        MONTH(orderdate) AS mon,
        AVG(daystoship) AS avg_shipping_days
    FROM
        JAGUAR_DB.JAGUAR_TASKS_SCHEMA.SHIPPING_BY_DATE
    WHERE
        yr = (SELECT yr FROM JAGUAR_DB.JAGUAR_TASKS_SCHEMA.year_month WHERE ID = (SELECT MAX(ID) FROM year_month))
        AND
        mon = (SELECT mon FROM JAGUAR_DB.JAGUAR_TASKS_SCHEMA.year_month WHERE ID = (SELECT MAX(ID) FROM year_month))
    GROUP BY
        YEAR(orderdate), MONTH(orderdate);
```

`AFTER insert_shipping_by_date_rows` (no `SCHEDULE`) makes this a **child task** — it never fires on its own clock, only immediately after its parent succeeds.

```sql
CREATE OR REPLACE TASK increment_year_month
    WAREHOUSE = 'JAGUAR_WH'
    AFTER average_monthly_shipping
AS
    INSERT INTO year_month (yr, mon)
    SELECT DISTINCT
        IFF(mon = 12, yr + 1, yr) AS YR,
        IFF(mon = 12, 1, mon + 1) AS MON
    FROM year_month
    WHERE ID = (SELECT MAX(ID) FROM year_month);
```

This advances the cursor to next month (rolling the year over when December ticks to January), so the next firing of the root task processes a different month.

```sql
CREATE OR REPLACE PROCEDURE stop_tasks()
    RETURNS string
    LANGUAGE javascript
    STRICT
AS
$$
    var r = 'continue';
    var mon = snowflake.createStatement({sqlText: 'SELECT mon FROM JAGUAR_DB.JAGUAR_TASKS_SCHEMA.year_month WHERE ID = (SELECT MAX(ID) FROM year_month);'});

    var result = mon.execute();
    result.next();
    var x = result.getColumnValue(1);

    if (x >= 11) {
        var killstmt1 = snowflake.createStatement({sqlText: 'ALTER TASK insert_shipping_by_date_rows SUSPEND;'});
        var killstmt2 = snowflake.createStatement({sqlText: 'ALTER TASK average_monthly_shipping SUSPEND;'});
        var killstmt3 = snowflake.createStatement({sqlText: 'ALTER TASK increment_year_month SUSPEND;'});

        killstmt1.execute();
        killstmt2.execute();
        killstmt3.execute();

        r = 'stopped';
    }
    return r;
$$;

CREATE OR REPLACE TASK stop_tasks
    WAREHOUSE = 'JAGUAR_WH'
    AFTER increment_year_month
AS
    CALL stop_tasks();
```

This procedure (and its wrapping task) is the safety valve: once the cursor's month reaches 11 (November), it suspends all three upstream tasks so the tree stops advancing — without this, the tree would run every minute indefinitely, silently consuming credits. See [Lab 12](12-lab-12-udfs-stored-procedures.md) for a full explanation of stored procedures and `snowflake.createStatement`.

## Step 4 — Start the Tree

```sql
SELECT SYSTEM$TASK_DEPENDENTS_ENABLE('insert_shipping_by_date_rows');
```

`SYSTEM$TASK_DEPENDENTS_ENABLE` recursively resumes every task in the tree rooted at the task you name — a single call instead of four separate `ALTER TASK ... RESUME` statements.

## Step 5 — Monitor Execution

```sql
SELECT * FROM year_month;
SELECT * FROM SHIPPING_BY_DATE;
SELECT * FROM avg_shipping_in_days;

DESCRIBE TASK insert_shipping_by_date_rows;
DESCRIBE TASK average_monthly_shipping;
DESCRIBE TASK increment_year_month;
```

**Expected result over the next 10–15 minutes:** `year_month` gains a new row roughly once a minute, `SHIPPING_BY_DATE` accumulates raw rows, and `avg_shipping_in_days` gains a new aggregated month roughly once a minute. Re-run these queries every minute or two to watch it progress. You can also check **Activity → Task History** in Snowsight for a visual run log, including any failures.

## Step 6 — Stop the Tree (Manual Option)

If you don't want to wait for the built-in stop condition:

```sql
ALTER TASK insert_shipping_by_date_rows SUSPEND;
```

Suspending only the root task is enough — its children never fire without it, since they're all chained via `AFTER`, not their own schedules.

## Step 7 — Cleanup

```sql
-- DESTRUCTIVE: drops every object created in this lab.
DROP TABLE shipping_by_date;
DROP TABLE avg_shipping_in_days;
DROP TABLE year_month;
DROP TASK insert_shipping_by_date_rows;
DROP TASK average_monthly_shipping;
DROP TASK increment_year_month;
DROP TASK stop_tasks;
DROP SCHEMA JAGUAR_TASKS_SCHEMA;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

**Important:** run this cleanup even if you let the built-in `stop_tasks` procedure fire — that procedure suspends the tasks, it does not drop them or the schema, and a suspended task consumes no compute but still exists as an account object until explicitly dropped.

## Common Errors and Fixes

### Tasks created but nothing happens

Newly created tasks are **suspended by default** — creating a task doesn't start it. You must explicitly resume it (directly, or via `SYSTEM$TASK_DEPENDENTS_ENABLE` as in Step 4).

### `Task ... cannot be altered, enabled, or resumed: not enough privileges`

Running tasks with `WAREHOUSE = 'JAGUAR_WH'` requires the role creating/resuming the task to have `USAGE` on that warehouse. If you switched roles mid-lab, re-check `SHOW GRANTS ON WAREHOUSE JAGUAR_WH;`.

### The tree stops earlier than expected, or the `stop_tasks` condition never triggers

`stop_tasks` checks `mon >= 11`, meaning it fires once the cursor reaches November of whatever starting year — check `SELECT * FROM year_month ORDER BY id DESC;` to see exactly where the cursor currently sits, and be patient if it started at January (month 1), since it needs 10 more firings to reach November.

### Warehouse is still resuming/suspending every minute after cleanup

Confirm every task was actually suspended (`SHOW TASKS;` — check the `state` column) before assuming cleanup is complete; `DROP TASK` on a still-running scheduled task is allowed but double-check nothing was missed.

## Why This Matters in the Real World

Task trees like this back a huge share of "batch ELT" patterns inside Snowflake: land raw data, transform it in stages, and roll forward a watermark/cursor — all without an external orchestrator. The explicit stop condition here is a real pattern too: production task pipelines commonly include monitoring/alerting or hard stop conditions specifically to prevent a misconfigured schedule from running (and billing) indefinitely.

## Lab Completion Checklist

- [ ] `JAGUAR_TASKS_SCHEMA` and its three tables created
- [ ] Four-task tree created (`insert_shipping_by_date_rows` → `average_monthly_shipping` → `increment_year_month` → `stop_tasks`)
- [ ] Tree started with `SYSTEM$TASK_DEPENDENTS_ENABLE`
- [ ] Progress observed in `year_month`, `SHIPPING_BY_DATE`, and `avg_shipping_in_days` over several minutes
- [ ] Tree stopped (either via the built-in condition or manual `SUSPEND`)
- [ ] All lab tables, tasks, and the schema dropped
- [ ] Warehouse suspended

## What You Should Remember

- Only the root task in a tree has a `SCHEDULE`; every other task uses `AFTER <parent>`.
- New tasks are suspended by default — they must be explicitly resumed to run.
- `SYSTEM$TASK_DEPENDENTS_ENABLE` resumes an entire tree in one call.
- Tasks run against a warehouse and bill like any other query — an unsuspended scheduled task keeps costing credits indefinitely.
- Suspending a task stops it from running but does not drop it — cleanup still requires `DROP TASK`.
