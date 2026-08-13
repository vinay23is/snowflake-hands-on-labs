# Lab 03 — Understanding and Working with SnowSQL (Optional)

## What This Lab Teaches

SnowSQL is Snowflake's command-line client. This lab has you install/access it, run interactive SQL from a terminal instead of Snowsight, insert data, and run a saved `.sql` script non-interactively. It's marked optional because everything except `GET`/`PUT` (file upload/download to a stage) can also be done in Snowsight — but SnowSQL (or another Snowflake driver/CLI) is genuinely required whenever you need to move files between your local machine and a stage from the command line.

> By the end of this lab, you should understand what SnowSQL is for, how to connect with it, how to run ad hoc SQL and a saved script through it, and when you actually need it instead of Snowsight.

## Concepts Before You Start

**Why a CLI when there's already a web UI?** Snowsight is great for interactive, exploratory work. SnowSQL (and Snowflake's other drivers/connectors) is what you use for automation: scheduled jobs, CI/CD pipelines, and — relevant to this lab — scripted file transfer to and from stages using `PUT` and `GET`.

**Sessions are independent.** Every SnowSQL connection and every Snowsight worksheet is its own session with its own current role/warehouse/database/schema. Nothing you set in one carries into another unless it's a *user*-level default (`DEFAULT_ROLE`, etc., from Lab 01).

## Objects Used in This Lab

```text
Role:      SYSADMIN   (source material used TRAINING_ROLE)
Warehouse: JAGUAR_WH
Database:  JAGUAR_DB
Table:     JAGUAR_TBL, JAGUAR_SCHEMA.MEMBERS (created in Labs 01-02)
```

## Environment Note — Installing SnowSQL

The original lab used an instructor-hosted Jupyter/terminal environment (`labs.snowflakeuniversity.com`) that only existed for the duration of the class and is not available to you. Instead, install SnowSQL directly on your own machine:

1. Download the installer for your OS from Snowflake's [SnowSQL install & config documentation](https://docs.snowflake.com/en/user-guide/snowsql-install-config) (search "SnowSQL install" if that path changes — Snowflake occasionally reorganizes its docs site).
2. After installing, connect from a terminal:

```bash
snowsql -a <your_account_identifier> -u <your_username>
```

Your account identifier is the part of your Snowsight URL before `.snowflakecomputing.com` (for example, `xy12345` or an org-account-name pair like `myorg-myaccount`).

**Modern alternative for simple file transfer:** if all you need is to get a file into or out of an internal stage and you'd rather not install anything, Snowsight's **Data → Databases → (database) → Stages → (stage) → + Files** button lets you upload files to a stage directly from the browser, and you can download query results directly from the results grid. This covers a lot of the same ground as `PUT`/`GET` for casual use — but `GET`/`PUT` themselves are still SnowSQL/driver-only operations; there's no `GET`/`PUT` SQL command that runs from a plain Snowsight worksheet.

## Step 1 — Verify Your Role

```sql
SELECT CURRENT_ROLE();
```

If this isn't `SYSADMIN` (or whatever your default role is), switch with `USE ROLE SYSADMIN;`.

## Step 2 — Recreate Lab Objects if Needed

If you're running this lab independently of Labs 01–02:

```sql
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
```

## Step 3 — Insert Data

```sql
INSERT INTO JAGUAR_TBL VALUES (2, 'A', 'UK', '2005-11-02');
INSERT INTO JAGUAR_TBL VALUES (4, 'C', 'SP', '2005-11-02');
INSERT INTO JAGUAR_TBL VALUES (3, 'C', 'DE', '2005-11-02');

INSERT INTO JAGUAR_TBL VALUES
    (1, 'ORDERC007', 'JAPAN', '2005-11-02'),
    (7, 'ORDERF821', 'UK', '2005-11-03'),
    (12, 'ORDERB029', 'USA', '2005-11-03');

SELECT * FROM JAGUAR_TBL
ORDER BY id;
```

> **Note:** the original lab wrote dates as `'11/02/2005'` (MM/DD/YYYY). This repository uses ISO `'2005-11-02'` (YYYY-MM-DD) instead, because Snowflake's default `DATE_INPUT_FORMAT` is `AUTO`, which reliably parses ISO order but can misinterpret ambiguous `MM/DD/YYYY` strings depending on session settings — ISO format removes the ambiguity entirely and is the format you should default to any time you hardcode a date literal.

## Step 4 — Insert Into the MEMBERS Table

Using the `MEMBERS` table created in [Lab 02](02-lab-02-storage-and-compute.md):

```sql
INSERT INTO JAGUAR_DB.JAGUAR_SCHEMA.members
VALUES
    (103, 'Barbra', 'Streisand', '2019-10-05', 'silver'),
    (95, 'Ray', 'Bradbury', '2006-06-06', 'bronze'),
    (111, 'Daenerys', 'Targaryen', '2019-02-04', 'gold'),
    (87, 'Homer', 'Simpson', '1998-03-01', 'gold');

SELECT * FROM JAGUAR_DB.JAGUAR_SCHEMA.members;
```

## Step 5 — Exit SnowSQL

```text
!exit
```

`!exit` (with the leading `!`) is a SnowSQL-specific meta-command, not SQL — it only works inside the SnowSQL CLI, not in a Snowsight worksheet.

## Step 6 — Run a Script Non-Interactively

Create a file named `script.sql` locally:

```sql
USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
USE DATABASE JAGUAR_DB;
USE SCHEMA PUBLIC;
SELECT * FROM JAGUAR_TBL;
```

Then from a terminal, in the same directory as the script (or supplying the full path):

```bash
snowsql -a <your_account_identifier> -u <your_username> -f script.sql
```

You'll be prompted for your password, then SnowSQL runs every statement in the file in order, prints the output, and exits automatically — this is the pattern behind most Snowflake automation that isn't using a full application driver.

## Common Errors and Fixes

### `Could not connect to Snowflake backend` / connection refused

Check your account identifier — it's easy to include the full `.snowflakecomputing.com` suffix by mistake; SnowSQL's `-a` flag wants just the identifier portion.

### `Object 'JAGUAR_TBL' does not exist or not authorized`

The script sets its own context at the top (`USE ROLE` / `USE WAREHOUSE` / `USE DATABASE` / `USE SCHEMA`); if any of those objects don't exist yet in your account, create them first (Step 2 above, or run Lab 01/02 first).

### `!exit` typed into a Snowsight worksheet does nothing (or errors)

Expected — that command only exists inside the SnowSQL CLI. In Snowsight, just close the worksheet tab.

## Why This Matters in the Real World

Any production Snowflake usage beyond ad hoc analysis eventually needs a non-interactive path: scheduled dbt runs, CI/CD deployment scripts, ETL orchestration, and bulk file loads/unloads to stages from outside Snowflake all go through a CLI or driver, not through someone clicking around in Snowsight. Getting comfortable running a `.sql` script from the command line is a small but real step toward that.

## Lab Completion Checklist

- [ ] SnowSQL installed (or the modern Snowsight file-upload alternative understood)
- [ ] Connected interactively and verified `CURRENT_ROLE()`
- [ ] Inserted rows into `JAGUAR_TBL` and `MEMBERS`
- [ ] Exited SnowSQL with `!exit`
- [ ] Ran `script.sql` non-interactively with `-f`

## What You Should Remember

- SnowSQL is for automation and for `PUT`/`GET`; Snowsight covers nearly everything else.
- Every SnowSQL connection is an independent session — no shared state with your Snowsight worksheets except user-level defaults.
- `!exit` is a SnowSQL meta-command, not SQL.
- Prefer ISO date literals (`YYYY-MM-DD`) to avoid ambiguous parsing.
- `snowsql -f <file>` is the non-interactive scripting pattern used throughout Snowflake automation.
