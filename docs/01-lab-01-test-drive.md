# Lab 01 — Take a Quick Test Drive

## What This Lab Teaches

This is your first contact with a Snowflake account: creating a warehouse and database through the UI, then recreating them with SQL, setting your personal default context, and running your first queries against Snowflake's built-in sample dataset.

> By the end of this lab, you should understand how to create a warehouse and database (both through Snowsight's UI and with SQL), how to set a default role/warehouse/database/schema for your user so every new worksheet starts in the right place, and how to run basic aggregate queries (`COUNT`, `SUM`, `MIN`, `MAX`, `GROUP BY`) against sample data.

## Concepts Before You Start

**Virtual warehouse.** A warehouse is compute — the engine that runs your queries. It does not store data. You choose a size (`X-Small` is the smallest and cheapest, and is enough for every exercise in this lab) and Snowflake bills you in credits for the seconds it's running. A warehouse left running with nothing to do still burns credits, which is why every lab in this repository ends by suspending the warehouse.

**Database and schema.** A database is a container for schemas; a schema is a container for tables, views, and other objects. Every table lives in exactly one schema. `PUBLIC` is a default schema Snowflake creates automatically inside every new database.

**Default context (`DEFAULT_ROLE`, `DEFAULT_NAMESPACE`, `DEFAULT_WAREHOUSE`).** These are properties on a *user*, not a session. Once set, every new worksheet you open starts with that role, database.schema, and warehouse already selected — you don't have to run `USE` statements every time.

## Objects Used in This Lab

```text
Role:      SYSADMIN   (source material used TRAINING_ROLE; see Environment Note below)
Warehouse: JAGUAR_WH
Database:  JAGUAR_DB
Schema:    PUBLIC
Table:     JAGUAR_TBL
Sample data used: SNOWFLAKE_SAMPLE_DATA.TPCH_SF1 (ORDERS, SUPPLIER, PARTSUPP, LINEITEM)
```

`SNOWFLAKE_SAMPLE_DATA` is a database Snowflake attaches to every account automatically via a share — you don't need to create or load it. `TPCH_SF1` is a schema inside it holding the standard TPC-H benchmark dataset at "scale factor 1" (roughly 6 million rows in `LINEITEM`).

## Important Environment Note

The original lab has you log in as a classroom-assigned animal-name user (e.g. `JAGUAR`) and switch to a pre-created `TRAINING_ROLE`. In your own account you'll use your own username, and per this repository's standing instruction, every `USE ROLE TRAINING_ROLE` becomes `USE ROLE SYSADMIN`. `SYSADMIN` is a built-in Snowflake role with the privileges to create warehouses, databases, and other objects — it's the right day-to-day role for someone building and querying objects, which is exactly what this lab does.

## Step 1 — Create a Warehouse Through the UI

In Snowsight: **Admin → Warehouses → + Warehouse**. Name it `JAGUAR_WH`, size `X-Small`, and create it. (The classic-console navigation the original lab describes — a top ribbon with a "Warehouses" icon — was retired when Snowsight became the only UI; the Admin → Warehouses page is its modern equivalent.)

## Step 2 — Create a Database Through the UI

**Data → Databases → + Database**, name it `JAGUAR_DB`.

## Step 3 — Create a Table Through the UI

Inside `JAGUAR_DB`, create a table named `JAGUAR_TBL` in the `PUBLIC` schema with these four columns:

| Column | Type |
| --- | --- |
| `ID` | `NUMBER(38,0)` |
| `NAME` | `STRING(10)` |
| `COUNTRY` | `VARCHAR(20)` |
| `ORDER_DATE` | `DATE` |

The precision/length in parentheses is required for `NUMBER`, `STRING`, and `VARCHAR` in the UI table builder — omitting it produces an error there. In SQL, omitting it is legal (Snowflake applies generous defaults), but being explicit is good practice and is what Step 4 does.

## Step 4 — Recreate Everything with SQL

Doing the same steps in SQL is what you'll actually use day to day — the UI walkthrough above exists so you've seen where these objects live in Snowsight. Open a new worksheet named **Test Drive** and run:

```sql
USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
USE DATABASE JAGUAR_DB;
USE SCHEMA PUBLIC;

-- Dropping the database also drops every table inside it (JAGUAR_TBL included).
-- A warehouse is NOT required to create or drop databases/schemas/tables —
-- those are metadata operations handled by the cloud services layer.
DROP DATABASE JAGUAR_DB;

DROP WAREHOUSE JAGUAR_WH;

CREATE DATABASE JAGUAR_DB;

CREATE OR REPLACE TABLE JAGUAR_DB.PUBLIC.JAGUAR_TBL (
    id NUMBER(38,0),
    name STRING(10),
    country VARCHAR(20),
    order_date DATE
);

-- INITIALLY_SUSPENDED means the warehouse is created in a stopped state and
-- won't burn credits until something actually needs it.
CREATE WAREHOUSE JAGUAR_WH
    WAREHOUSE_SIZE = XSmall
    INITIALLY_SUSPENDED = TRUE
    AUTO_SUSPEND = 300;
```

`AUTO_SUSPEND = 300` means the warehouse will automatically suspend itself after 300 seconds (5 minutes) of inactivity — a safety net so you don't have to remember to suspend it every single time.

## Step 5 — Set Your Default Context

```sql
USE ROLE SECURITYADMIN;
ALTER USER <your_username>
    SET
    DEFAULT_ROLE = SYSADMIN
    DEFAULT_NAMESPACE = JAGUAR_DB.PUBLIC
    DEFAULT_WAREHOUSE = JAGUAR_WH;
```

**Why `SECURITYADMIN` here, specifically:** altering another user's (or your own) login properties is user-management territory, which in Snowflake's built-in role hierarchy belongs to `SECURITYADMIN`, not `SYSADMIN`. `SYSADMIN` manages warehouses, databases, and other data objects; `SECURITYADMIN` manages users, roles, and grants. This is one of the few places in this repository where staying on `SYSADMIN` genuinely won't work — you'll get an insufficient-privileges error.

Replace `<your_username>` with your actual Snowflake login name (the source material used `JAGUAR`, the classroom-assigned animal name).

Log out and back in, then open a new worksheet and confirm the context is already set — no `USE` statements needed.

## Step 6 — Turn On Code Highlighting (Optional UI Setting)

Click the **…** menu near the worksheet context bar and choose **Turn on Code Highlight** if you'd like SQL keywords colorized. This is a personal preference setting with no effect on query behavior.

## Step 7 — Explore Sample Data

```sql
USE ROLE SYSADMIN;

SHOW TABLES;

SELECT COUNT(*) FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS;

SELECT * FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.SUPPLIER LIMIT 10;

SELECT MAX(o_totalprice) FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS;

SELECT o_orderpriority, SUM(o_totalprice)
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS
GROUP BY o_orderpriority
ORDER BY SUM(o_totalprice);

SELECT o_orderpriority, SUM(o_totalprice)
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS
GROUP BY o_orderpriority
ORDER BY o_orderpriority;
```

The first `ORDER BY` sorts by the summed value (smallest total first); the second sorts alphabetically by priority label — same rows, different presentation. This is worth running both ways to see how `ORDER BY` can reference either a selected column or an aggregate expression.

**Expected results:** `SHOW TABLES` returns `JAGUAR_TBL` (plus system/sample objects depending on your context). `COUNT(*)` on `ORDERS` at TPC-H scale factor 1 returns 1,500,000. Your `MAX(o_totalprice)` and grouped sums will match the standard TPC-H SF1 dataset regardless of account, since it's static reference data.

## Exercise 1

### Question

Write a query that returns `ps_partkey`, `ps_suppkey`, and `ps_availqty` from the `PARTSUPP` table, ordered by part key.

### Solution

```sql
SELECT ps_partkey, ps_suppkey, ps_availqty
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.PARTSUPP
ORDER BY ps_partkey;
```

### Why This Works

`SELECT` names exactly the three columns asked for — no `*`, so no extra columns to scroll past. `ORDER BY ps_partkey` sorts the result set numerically by part key; since multiple suppliers stock the same part, you'll see the same `ps_partkey` repeated across several rows, each with a different `ps_suppkey` and `ps_availqty`.

## Exercise 2

### Question

Rewrite the previous query to return just the part key and the *total* available quantity across all suppliers combined, grouped and ordered by part key. How many rows does the grouped version return, versus the ungrouped `PARTSUPP` table?

### Solution

```sql
SELECT ps_partkey, SUM(ps_availqty)
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.PARTSUPP
GROUP BY ps_partkey
ORDER BY ps_partkey;
```

### Why This Works

`GROUP BY ps_partkey` collapses every row sharing the same part key into a single output row, and `SUM(ps_availqty)` adds up the quantity column within each group. One row comes out per distinct `ps_partkey` — TPC-H SF1 has 200,000 distinct part keys, out of 800,000 total rows in `PARTSUPP` (each part is stocked by exactly 4 suppliers in this dataset, so 800,000 / 4 = 200,000).

## Exercise 3

### Question

Find the lowest- and highest-priced items in the `LINEITEM` table, based on extended price.

### Solution

```sql
SELECT MIN(l_extendedprice), MAX(l_extendedprice)
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.LINEITEM;
```

### Why This Works

`MIN` and `MAX` are aggregate functions that scan the whole column and return the smallest and largest values respectively. At TPC-H SF1, this returns a minimum around **901.00** and a maximum around **104,949.50**.

## Important Lab Correction

### Original Lab

The source material states: *"What are the lowest and hightest prices returned? (Answer: 104949.50 and 901.00)"* — listing the answer as (lowest, highest) = (104949.50, 901.00).

### Recommended Approach

The correct pairing is **lowest = 901.00, highest = 104949.50**. The answer key in the original material has the two values swapped.

### Why

104949.50 is larger than 901.00, so it cannot be the "lowest" value — `MIN(l_extendedprice)` returns the smaller number and `MAX(l_extendedprice)` returns the larger one, matching the order the columns were selected in (`MIN` first, `MAX` second). When you run the query yourself, sanity-check that your `MIN` result actually reads smaller than your `MAX` result rather than trusting an answer key blindly — a good habit for every lab that includes "expected" numeric answers.

## Step 8 — Suspend the Warehouse

```sql
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

## Common Errors and Fixes

### `Object 'JAGUAR_TBL' does not exist or not authorized`

Your context isn't pointed at `JAGUAR_DB.PUBLIC`. Check with:

```sql
SELECT CURRENT_DATABASE(), CURRENT_SCHEMA();
```

### `SQL compilation error: syntax error line 1 at position ... unexpected 'STRING'`

If you typed the table DDL without the length on `STRING(10)`/`VARCHAR(20)` in the *UI wizard* it will reject the definition (the CLI/SQL path is more forgiving). Re-check the column definitions against Step 3.

### `Warehouse 'JAGUAR_WH' cannot be suspended` / already suspended

Not an error you'll hit in this lab's happy path, but you will in Lab 02 — see that lab's troubleshooting section for the explanation.

## Why This Matters in the Real World

Setting a default role/warehouse/namespace per user is exactly what teams do for every analyst and service account in production — nobody wants to type four `USE` statements at the top of every worksheet or every scheduled job. Getting comfortable with `SNOWFLAKE_SAMPLE_DATA` now also means you have a large, realistic dataset available in *any* Snowflake account (trial or production) whenever you want to practice a new concept without loading your own data first.

## Lab Completion Checklist

- [ ] `SYSADMIN` role used in place of `TRAINING_ROLE`
- [ ] `JAGUAR_WH` warehouse created (X-Small, initially suspended)
- [ ] `JAGUAR_DB` database and `JAGUAR_TBL` table created
- [ ] Default role/warehouse/namespace set for your user
- [ ] Sample-data queries executed and results sanity-checked
- [ ] Exercises 1–3 completed
- [ ] Warehouse suspended at the end of the lab

## What You Should Remember

- Warehouses provide compute; databases organize storage — they are independent hierarchies.
- `DROP DATABASE` cascades to every object inside it; there is no confirmation prompt in SQL.
- `DEFAULT_ROLE` / `DEFAULT_NAMESPACE` / `DEFAULT_WAREHOUSE` are per-user settings, changed with `ALTER USER` under `SECURITYADMIN`.
- `SNOWFLAKE_SAMPLE_DATA` is present in every Snowflake account — no setup required.
- Always sanity-check `MIN`/`MAX` results against each other rather than trusting a remembered answer.
