# Lab 02 — Work with Storage and Compute

## What This Lab Teaches

This lab makes the storage/compute separation from the fundamentals doc concrete: you'll browse a large shared database through Snowsight, create your own schema and table, look at real storage-usage metadata, run a query that needs no warehouse at all, and practice creating, resizing, and dropping virtual warehouses.

> By the end of this lab, you should understand how databases/schemas/tables relate to each other in the UI, how to inspect storage usage, how a query can sometimes run with zero compute, and how to create and manage warehouse lifecycle and sizing with SQL.

## Concepts Before You Start

**Object hierarchy in Snowsight.** Every table and view you browse belongs to exactly one schema, and every schema belongs to exactly one database — browsing `Data → Databases` is literally walking that tree. A table name is only unique *within* its schema, so it's completely normal (and, as you'll see, deliberate in this lab) to find a table called `LINEITEM` in five different schemas.

**Storage usage vs. compute usage.** Snowflake bills storage (the bytes your tables and stages occupy, including Time Travel and Fail-safe copies — see Lab 16) separately from compute (warehouse credits). The Account section of Snowsight breaks down storage by category: total, database, stage, and fail-safe.

**Metadata-only queries.** Some queries — `COUNT(*)` with no filter, `MIN`/`MAX` on a clustering-tracked column — can occasionally be answered entirely from statistics Snowflake's cloud services layer already tracks about a table, without spinning up a warehouse. You'll trigger and identify one of these in this lab.

## Objects Used in This Lab

```text
Role:      SYSADMIN   (source material used TRAINING_ROLE)
Warehouse: JAGUAR_WH, JAGUAR_WH2 (created and dropped in this lab)
Database:  JAGUAR_DB
Schema:    JAGUAR_DB.JAGUAR_SCHEMA (new in this lab)
Table:     MEMBERS
Reference: TRAINING_DB (see Environment Note), SNOWFLAKE_SAMPLE_DATA
```

## Environment Note — `TRAINING_DB`

The original lab opens by browsing a shared `TRAINING_DB` database that the instructor pre-loaded with multiple copies of the TPC-H dataset at different scale factors (`TPCH_SF1`, `TPCH_SF10`, etc.), specifically to demonstrate that two tables with the identical schema can hold very different row counts. `TRAINING_DB` does not exist in a personal account. Substitute `SNOWFLAKE_SAMPLE_DATA` — it ships with exactly this kind of side-by-side comparison built in: `SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.LINEITEM` and `SNOWFLAKE_SAMPLE_DATA.TPCH_SF10.LINEITEM` have identical column definitions and a 10x difference in row count, which is the same teaching point the original lab makes.

## Step 1 — Browse a Shared Database

In Snowsight: **Data → Databases → SNOWFLAKE_SAMPLE_DATA**. Click **Schemas** to see the list (`TPCH_SF1`, `TPCH_SF10`, `TPCH_SF100`, `TPCH_SF1000`, `TPCDS_SF10TCL`, `TPCDS_SF100TCL`, and others depending on your account). Click into `TPCH_SF1`, then the `LINEITEM` table, and review its column structure. Use the breadcrumb trail to go back up to `SNOWFLAKE_SAMPLE_DATA`, then open the `LINEITEM` table inside `TPCH_SF10`.

**What you should notice:** the column list is identical between the two. The only difference is data volume — `TPCH_SF10` holds roughly 10x the rows of `TPCH_SF1` (matching its "scale factor 10" name). Sort the table list by name to see every `LINEITEM` table across every schema side by side, and compare their reported sizes.

Browse the **Views**, **Schemas**, and **File Formats** tabs as well, to see that all of these object types live inside a schema — there is no such thing as a table or view that exists outside of one.

## Step 2 — Create and Organize Objects

Open **Data → Databases → JAGUAR_DB → Tables → + Create**. Notice the wizard requires you to pick a schema before it lets you define columns — Snowflake enforces the hierarchy even in the UI. Cancel out of table creation, then browse the **Views**, **Stages**, **File Formats**, and **Sequences** tabs on `JAGUAR_DB` and click **Create** on each just to see the dialog; cancel each one without creating anything.

Now do the real object creation in a new worksheet named **Create Objects**:

```sql
USE ROLE SYSADMIN;

CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;

CREATE SCHEMA JAGUAR_DB.JAGUAR_SCHEMA;

USE SCHEMA JAGUAR_DB.JAGUAR_SCHEMA;

CREATE TABLE members (
    id INT,
    first_name VARCHAR(20),
    last_name VARCHAR(30),
    member_since DATE,
    level VARCHAR(6)
);

SELECT * FROM members;
```

`CREATE SCHEMA JAGUAR_DB.JAGUAR_SCHEMA` uses the fully qualified path so the schema lands in the right database regardless of your current context. After creating it, Snowsight automatically switches your worksheet's context to the new schema. The final `SELECT * FROM members` returns zero rows — that's expected, it just confirms the columns exist.

## Step 3 — Review Storage Usage

In Snowsight: **Admin → Cost Management** (in older Snowsight versions, **Account → Billing & Usage**) shows average storage over time, broken into **Total**, **Database**, **Stage**, and **Fail-safe** categories. Toggle between months using the date picker, and note that the y-axis scale changes with the data — two visually similar months can represent very different absolute storage amounts, so read the axis, not just the shape.

Then pull the same kind of data with SQL, using the automatically-created `INFORMATION_SCHEMA`:

```sql
SELECT *
FROM TABLE(INFORMATION_SCHEMA.DATABASE_STORAGE_USAGE_HISTORY(
    DATEADD('days', -10, CURRENT_DATE()), CURRENT_DATE()
));
```

`INFORMATION_SCHEMA` is a schema Snowflake creates automatically inside every database, holding metadata about that database's own objects and usage. `DATABASE_STORAGE_USAGE_HISTORY` is a table function — it returns a set of rows (one per day, per database) rather than a single value, which is why it appears inside a `FROM TABLE(...)` clause instead of a scalar `SELECT`.

## Step 4 — Run a Query With No Virtual Warehouse

```sql
ALTER WAREHOUSE JAGUAR_WH SUSPEND;

USE SCHEMA SNOWFLAKE_SAMPLE_DATA.TPCH_SF1;

-- Disables the query RESULT cache specifically (see Lab 05 for the full
-- picture of all three Snowflake caches).
ALTER SESSION SET USE_CACHED_RESULT = FALSE;

SELECT MIN(l_orderkey), MAX(l_orderkey), COUNT(*)
FROM lineitem;
```

**Expected result:** this returns almost instantly even though your warehouse is suspended and the result cache is off. Click the **Query ID** in the results pane, open the query detail page, and click the **Profile** tab. It should say **METADATA-BASED RESULT** — Snowflake tracks min/max/count statistics about each table as part of normal metadata maintenance, and answered this particular query straight from that metadata without ever starting a warehouse. Not every query can do this — only ones asking for exactly the kind of aggregate Snowflake already tracks, with no filtering `WHERE` clause.

## Step 5 — Work with Virtual Warehouses

```sql
CREATE WAREHOUSE JAGUAR_WH2
    WAREHOUSE_SIZE = XSMALL
    AUTO_RESUME = TRUE
    AUTO_SUSPEND = 300
    MIN_CLUSTER_COUNT = 1
    MAX_CLUSTER_COUNT = 1
    INITIALLY_SUSPENDED = TRUE
    COMMENT = 'Another warehouse for completing labs';
```

Unlike the UI-created `JAGUAR_WH` from Lab 01 (which starts running immediately), `INITIALLY_SUSPENDED = TRUE` here means `JAGUAR_WH2` won't start until a query actually needs it. Creating a warehouse with SQL also automatically makes it your session's current warehouse.

```sql
SHOW WAREHOUSES;
```

**Expected result:** in the original classroom, this listed every student's warehouse, because everyone shared `TRAINING_ROLE` and objects granted to a role are visible to everyone holding that role. In your own account you'll only see warehouses you (or roles you hold) have access to — typically just your own.

```sql
ALTER WAREHOUSE JAGUAR_WH2
    SET
    WAREHOUSE_SIZE = Small
    AUTO_SUSPEND = 600
    MAX_CLUSTER_COUNT = 3;

SHOW WAREHOUSES LIKE 'JAGUAR%';
```

`AUTO_SUSPEND = 600` is in seconds (600 / 60 = 10 minutes). Increasing `MAX_CLUSTER_COUNT` to 3 turns this into a **multi-cluster warehouse** — see [Lab 17](17-lab-17-warehouse-sizing.md) for what that buys you (it's about concurrency, not making a single query faster).

```sql
ALTER SESSION SET USE_CACHED_RESULT = FALSE;

SELECT *
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.NATION
LIMIT 10;
```

Check **Admin → Warehouses** and confirm `JAGUAR_WH2`'s status is now **Started** — because `AUTO_RESUME = TRUE`, it started itself the moment a query needed it.

```sql
ALTER WAREHOUSE JAGUAR_WH2 SUSPEND;

SHOW WAREHOUSES LIKE 'JAGUAR%';

ALTER WAREHOUSE JAGUAR_WH2 SET WAREHOUSE_SIZE = XSmall;

ALTER WAREHOUSE JAGUAR_WH2 SUSPEND;
```

You'll likely hit `Invalid state. Warehouse JAGUAR_WH2 cannot be suspended.` on the second `SUSPEND` above, on purpose — the warehouse is already suspended, and Snowflake won't let you "suspend" something that isn't running. This is not a bug in your SQL; it's confirmation the previous suspend already worked (see the Common Errors section below for more on this). It's safe to ignore and continue.

```sql
DROP WAREHOUSE JAGUAR_WH2;

SHOW WAREHOUSES LIKE 'JAGUAR%';
```

**Expected result:** `JAGUAR_WH` is still listed; `JAGUAR_WH2` is gone.

```sql
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

## Common Errors and Fixes

### `Object does not exist, or operation cannot be performed`

Almost always a context problem in this lab — you created `JAGUAR_SCHEMA` but your worksheet is still pointed at `PUBLIC`. Check with:

```sql
SELECT CURRENT_DATABASE(), CURRENT_SCHEMA();
```

### Storage/usage numbers look nearly empty

Expected on a new account — you've barely stored anything yet. The original lab material notes the same thing about a freshly started class. This is not an error.

### `SHOW WAREHOUSES` returns warehouses you don't recognize

If you're in a shared training account you may see objects created by others with the same role; in a personal account this shouldn't happen — if it does, double check `CURRENT_ROLE()`.

## Why This Matters in the Real World

Splitting workloads across multiple warehouses (an ETL warehouse, a BI warehouse, a data-science warehouse) is standard practice — it lets teams tune warehouse size and auto-suspend behavior independently per workload, and it makes cost attribution trivial because Snowflake bills compute per warehouse. Metadata-only query resolution is also a real cost lever: queries that only need `COUNT`/`MIN`/`MAX` on unfiltered tables can be essentially free if they hit the metadata path instead of spinning up compute.

## Lab Completion Checklist

- [ ] Browsed `SNOWFLAKE_SAMPLE_DATA` (or `TRAINING_DB` if available) to compare same-named tables across schemas
- [ ] Created `JAGUAR_DB.JAGUAR_SCHEMA` and the `MEMBERS` table
- [ ] Reviewed storage usage in Snowsight and via `INFORMATION_SCHEMA.DATABASE_STORAGE_USAGE_HISTORY`
- [ ] Ran a query that resolved via metadata with no active warehouse
- [ ] Created, resized, and dropped `JAGUAR_WH2`
- [ ] Observed the "already suspended" error and understood why it's expected
- [ ] `JAGUAR_WH` resized to XSmall and suspended at the end

## What You Should Remember

- A table name only needs to be unique within its schema — same name, different schema is completely normal.
- Storage and compute costs are tracked and displayed separately in Snowsight.
- Some aggregate queries can be answered from metadata with zero warehouse compute.
- `INITIALLY_SUSPENDED` and `AUTO_RESUME` control whether/when a warehouse starts; `AUTO_SUSPEND` (in seconds) controls when it stops.
- "Cannot be suspended, already suspended" is an expected state message, not a bug.
