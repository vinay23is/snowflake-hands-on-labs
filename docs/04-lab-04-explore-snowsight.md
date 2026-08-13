# Lab 04 — Explore Snowsight

## What This Lab Teaches

A guided tour of Snowsight itself: worksheets, context selection, auto-complete, query formatting, worksheet history, sorting/filtering results, folders, sharing, dashboards, and charting. This lab is less about SQL syntax and more about becoming fast and comfortable in the UI you'll use for every other lab.

> By the end of this lab, you should be able to create and organize worksheets, set context through the UI, use auto-complete and query formatting, filter and sort results interactively, build a chart from a query, and combine charts into a dashboard.

## Concepts Before You Start

**Worksheet context.** Every worksheet needs four things selected before a query can run: role, warehouse, database, and schema — this is the same "current context" concept from the fundamentals doc, just set by clicking dropdowns instead of running `USE` statements.

**Charts and dashboards are views onto a query, not separate data.** A Snowsight chart is generated from the result set of a worksheet's query. A dashboard is a collection of charts pulled from one or more worksheets. Nothing about creating a chart or dashboard changes the underlying tables.

## Environment Note — `SnowBearAir_DB.MODELED.MEMBERS`

The original lab has you browse and query `SnowBearAir_DB.MODELED.MEMBERS` — a dataset the instructor pre-loaded into the classroom account, with columns for `member_id`, `firstname`, `lastname`, `age`, `city`, `state`, `started_date`, and `points_balance`. This dataset does not exist in a personal account and was never created by any earlier lab in this package (it's a different table shape than the `MEMBERS` table you built in Lab 02).

This repository provides a substitute with the same shape: [`data/csv/members.csv`](../data/csv/members.csv), 40 synthetic member rows with exactly those columns. Load it once, then every query in this lab works by pointing at `JAGUAR_DB.MODELED.MEMBERS` instead of `SnowBearAir_DB.MODELED.MEMBERS`.

## Objects Used in This Lab

```text
Role:      SYSADMIN
Warehouse: JAGUAR_WH
Database:  JAGUAR_DB
Schema:    JAGUAR_DB.MODELED (new in this lab)
Table:     MEMBERS (member_id, firstname, lastname, age, city, state, started_date, points_balance)
Data file: data/csv/members.csv
```

## Step 0 — Load the Substitute Dataset

This step isn't in the original lab (which assumed the data already existed) but is required to make everything below runnable. See [Lab 09](09-lab-09-loading-unloading-data.md) for a full explanation of stages, file formats, and `COPY INTO` — for now, just run this once:

```sql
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

-- Upload data/csv/members.csv to this stage:
--   SnowSQL:   PUT file:///path/to/data/csv/members.csv @members_stage AUTO_COMPRESS=TRUE;
--   Snowsight: Data -> Databases -> JAGUAR_DB -> MODELED -> Stages -> members_stage -> + Files

COPY INTO MEMBERS
FROM @members_stage/members.csv.gz
FILE_FORMAT = (FORMAT_NAME = MEMBERS_CSV_FORMAT);

SELECT COUNT(*) FROM MEMBERS;  -- Expect 40
```

If you uploaded the file uncompressed instead of with `AUTO_COMPRESS`, point `COPY INTO` at `@members_stage/members.csv` instead of the `.csv.gz` path.

## Step 1 — Worksheets and Context

Open Snowsight and create a new worksheet (**+ Worksheet**, top right). Rename it by clicking the worksheet name dropdown and typing a new title — call it **Member List**. New worksheets are named with a date-time stamp by default; renaming them is worth doing immediately since you'll be scanning a worksheet list later.

Select your warehouse, database, and schema from the context bar above the SQL editor: `JAGUAR_WH`, `JAGUAR_DB`, `MODELED`.

> **Note:** the original lab describes importing worksheets from a "classic console" using a **Preview App** button. That workflow no longer exists — Snowsight has been Snowflake's only web UI for several years now, so there is nothing to "preview" or import from; simply create a new worksheet as described above.

## Step 2 — Preview Data and Write a Query

In the left navigation, browse to the `MEMBERS` table and click the preview icon to see a sample of rows and column types (Aa = text, 123 = numeric, clock = date/time) before writing any SQL.

Back in the worksheet, type (rather than paste, so you can see auto-complete suggestions) — press **Tab** to accept a suggestion:

```sql
SELECT * FROM MODELED.MEMBERS M;
```

Run it with the run button (or **Cmd/Ctrl+Enter**). Then practice auto-complete by placing your cursor right after `*`, typing `M.`, and selecting `member_id` from the suggestion list; repeat with `firstname` and `lastname` to build:

```sql
SELECT M.member_id, M.firstname, M.lastname FROM MODELED.members M;
```

Use the worksheet's **… → Format Query** to auto-format it.

## Step 3 — Worksheet History

Modify the query to add `city` and `state`, run it. Add `points_balance`, run it again. Click the dropdown below the run arrow to see previous versions of the worksheet with timestamps; hover to preview the SQL each version held, and select one to re-view its results. Return to the current version when done.

## Step 4 — Sorting and Column Filters

Click a column header (e.g., `state`) to select it, then the **…** next to the header for ascending/descending sort controls. Try the same on `points_balance`, and toggle **Show thousands separators**.

## Step 5 — Folders

From the home screen: **… (next to + Worksheet) → New Folder**, name it **Members Queries**. Navigate back to **My Worksheets**, open **Member List**, and use its **… → Move to → Members Queries**. Repeat for a second worksheet.

## Step 6 — A Second Worksheet: Aggregation

Create a worksheet named **Points for Members**:

```sql
SELECT m.age,
    COUNT(*) AS member_cnt,
    SUM(points_balance) AS points_sum,
    (points_sum / member_cnt)::INTEGER AS member_avg
FROM MODELED.MEMBERS M
GROUP BY 1;
```

`GROUP BY 1` groups by the first selected column (`age`) by ordinal position instead of repeating the column name — valid Snowflake SQL, and common in analytic queries, though spelling out `GROUP BY m.age` is more explicit and often preferred for readability in production code. `member_avg` divides two aliases defined earlier in the same `SELECT` list — Snowflake allows referencing a same-statement alias like this within later expressions in most clauses.

## Step 7 — Automatic Contextual Statistics (Filters Pane)

Run the query above, then look at the filter pane to the right of the results. Click the `member_avg` column's mini-graph — every other column collapses out of view and you get an interactive bar chart of that column's distribution. Click the tallest/last bar to filter the result set to just that range, then **Clear filter** to reset. Repeat on other columns to get a feel for how the filter pane works.

## Step 8 — Sharing a Worksheet

Create a new worksheet named **Shared WS** with a small query, e.g.:

```sql
SELECT member_id, points_balance
FROM MODELED.MEMBERS
LIMIT 10;
```

Click **Share** and enter a teammate's username if you have one available (a personal trial account with no other users can skip the actual share step — the point is knowing the feature exists for handing off analysis SQL to colleagues).

## Step 9 — Using a Filter Widget

Create a worksheet named **Query Filter**:

```sql
SELECT m.firstname, m.lastname, m.points_balance, m.started_date
FROM MODELED.MEMBERS m
WHERE m.started_date = :daterange;
```

The `:daterange` bind variable makes Snowsight render a **Date Range** control above the results. Click it, choose a custom range covering your data's `started_date` values (e.g. `2015-01-01` to `2023-12-31`), and apply.

## Step 10 — Charts (GROUP BY query)

Open **Points for Members**, click **Chart**. Change the chart type from **Line** to **Bar**. Set the X-Axis to `AGE` and the data series to `MEMBER_AVG`. Try the **Aggregation** dropdown and different **Appearance** options.

## Step 11 — Charts (non-aggregated query)

New worksheet, **Members Name List**:

```sql
SELECT
    (m.firstname || ' ' || m.lastname) AS Name,
    m.age,
    m.state,
    m.city,
    m.started_date,
    m.points_balance
FROM MODELED.MEMBERS m;
```

Chart it as a **Bar** chart with `POINTS_BALANCE` as the data value, aggregation **Sum**, X-Axis `AGE`. Add axis labels. Then swap the X-Axis to `STARTED_DATE` — notice the axis label text doesn't auto-update and needs to be set manually.

## Step 12 — Download a Chart

Use the **Download Chart** button (top right of the chart, an arrow over a line) to save it as a `.png`.

## Step 13 — Build a Dashboard

From the chart in Step 12's worksheet, use the create-dashboard flow (worksheet **…** menu, or **Home → + Dashboard**) and name it **Member Charts**. From inside the dashboard, use **… → View Chart** to re-enter edit mode; change the X-Axis bucketing on a date field to **Quarter** and relabel the axis accordingly.

Move the **Points for Members** worksheet's chart into the same dashboard via its **… → Move to → Member Charts**, and arrange both charts by dragging them.

## Step 14 — The Data Section

**Data → Databases**, browse into `JAGUAR_DB.MODELED.MEMBERS`, review **Details** and columns, and note that the same navigation surfaces functions and stored procedures alongside tables and views once you've created some (Labs 10 and 12).

## Step 15 — Cleanup

```sql
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

## Common Errors and Fixes

### `Bind variable :daterange has no value`

The date-range filter widget only appears once Snowsight recognizes the `:daterange` syntax in the query — make sure the whole `WHERE m.started_date = :daterange;` line is present and the query hasn't been run before the filter control renders.

### Chart shows no bars / empty

Usually means the query itself returned zero rows for the current filter state — clear filters in the results pane first, confirm the underlying query returns rows on its own, then reapply the chart.

### `Object 'MEMBERS' does not exist` under `MODELED`

You're missing Step 0 — the substitute dataset load. Confirm with `SELECT CURRENT_DATABASE(), CURRENT_SCHEMA();` and `SHOW TABLES IN SCHEMA JAGUAR_DB.MODELED;`.

## Why This Matters in the Real World

Dashboards and shareable worksheets are how most non-engineering stakeholders actually consume Snowflake — an analyst builds the query once, and a dashboard makes it a living report instead of a one-off export. Getting fast with auto-complete, formatting, and the filter pane is the same kind of investment as learning keyboard shortcuts in any tool you'll use daily.

## Lab Completion Checklist

- [ ] Substitute `MEMBERS` dataset loaded into `JAGUAR_DB.MODELED`
- [ ] Worksheets created, renamed, and moved into a folder
- [ ] Query written using auto-complete and formatted with Format Query
- [ ] Column sort and filter pane used
- [ ] Chart created from a `GROUP BY` query and from a non-aggregated query
- [ ] Chart downloaded as an image
- [ ] Dashboard created combining two charts
- [ ] Warehouse resized to XSmall and suspended

## What You Should Remember

- Snowsight is the only current web UI — there is no "classic console" to import from anymore.
- Worksheet context (role/warehouse/database/schema) must be set before a query can run.
- Bind variables like `:daterange` automatically render interactive filter widgets in Snowsight.
- Charts and dashboards are visualizations of a query's result set, not separate stored data.
- Folders and sharing exist to keep worksheets organized and reusable across a team.
