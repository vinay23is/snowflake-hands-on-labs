# Lab 06 — Work with Database Objects

## What This Lab Teaches

A tour of Snowflake's table types (permanent, temporary, transient), column and table alteration, table-creation shortcuts (`CREATE TABLE ... AS SELECT`, `CREATE TABLE ... LIKE`), auto-increment/default columns, and the three kinds of views (standard, secure, materialized).

> By the end of this lab, you should be able to choose the right table type for a use case, alter a table's columns safely, generate a table from a query, and explain the trade-offs between standard, secure, and materialized views.

## Concepts Before You Start

**Table types.** Snowflake has three:

| Type | Time Travel | Fail-safe | Session-scoped? | Typical use |
| --- | --- | --- | --- | --- |
| Permanent | Up to 90 days (edition-dependent) | 7 days | No | Regular production data |
| Transient | Up to 1 day | None | No | Staging/intermediate data you don't need Fail-safe protection for, to save storage cost |
| Temporary | 1 day (session lifetime) | None | Yes — dropped automatically when the session ends | Scratch data for a single script/session |

**Views.** A standard view stores only its defining query — every `SELECT` against it re-runs that query live. A secure view hides its definition and underlying query logic from users who only have access to the view (not the base tables) — used when you want to share derived data without exposing the source SQL or letting query optimization details leak table structure. A materialized view *does* store its own copy of the result, kept automatically in sync with the base table by Snowflake, trading storage and background maintenance compute for faster reads.

**`ALTER TABLE ... MODIFY COLUMN`.** Changing a column's data type in place is only allowed for compatible type changes (e.g., widening a `VARCHAR`'s length). Incompatible changes require dropping and re-adding the column, which discards existing data in that column.

## Objects Used in This Lab

```text
Role:      SYSADMIN
Warehouse: JAGUAR_WH
Database:  JAGUAR_DB
Schema:    PUBLIC
Tables:    permanent, temp, transient, my_orders, like_orders,
           autoincDefault_demo, members
Views:     orders_view, s_orders_view, m_orders_view, sm_view
```

## Step 1 — Permanent, Temporary, and Transient Tables

```sql
USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
USE DATABASE JAGUAR_DB;
USE SCHEMA PUBLIC;

CREATE TABLE permanent (id INT, first VARCHAR(20), last VARCHAR(30));
CREATE TEMPORARY TABLE temp (id INT, first VARCHAR(20), last VARCHAR(30));
CREATE TRANSIENT TABLE transient (id INT, first VARCHAR(20), last VARCHAR(30));

SHOW TABLES;
```

The `kind` column in the `SHOW TABLES` output tells you which is which.

Open a **second** worksheet (a new session) and run the same context setup plus `SHOW TABLES;` there. **Expected:** `permanent` and `transient` are visible, but `temp` is not — temporary tables belong to the session that created them and are invisible to (and unusable from) any other session. Back in your original worksheet:

```sql
DROP TABLE transient;
```

## Step 2 — Insert, Alter, and Describe

```sql
INSERT INTO permanent
VALUES (1, 'Jarit', 'Johnson'),
       (2, 'Shayla', 'Nguyen'),
       (3, 'Peewee', 'Herman');

SELECT * FROM permanent;

ALTER TABLE permanent ADD COLUMN comments STRING;

SELECT * FROM permanent;   -- comments column is NULL for all existing rows

DESCRIBE TABLE permanent;
```

**Expected result for `SELECT * FROM permanent` after the `ADD COLUMN`:** the new `comments` column shows `NULL` for every row — adding a column never backfills a value, it just makes the column available going forward. This is not an error.

Look at `DESCRIBE TABLE permanent`'s output for the `comments` column type: Snowflake's `STRING` type is an alias for `VARCHAR`, and the description will show it stored as `VARCHAR(16777216)` — the maximum length — because `STRING` with no explicit size defaults to the maximum.

```sql
ALTER TABLE permanent
    MODIFY COLUMN comments
    SET DATA TYPE VARCHAR(1000);
```

Widening isn't the issue here — you're actually *narrowing* the maximum length from 16,777,216 down to 1,000. Snowflake allows this as long as no existing data would be truncated (all values are currently `NULL`, so it succeeds). If existing rows had comments longer than 1,000 characters, this statement would fail rather than silently truncate data.

```sql
ALTER TABLE permanent DROP COLUMN comments;
ALTER TABLE permanent ADD COLUMN comments VARCHAR(1000);

DESCRIBE TABLE permanent;
```

Dropping and re-adding is the reliable way to reset a column's definition from scratch when a direct `MODIFY` isn't possible (e.g., an incompatible type change on a column that already has data).

## Step 3 — Create a Table from a Query

```sql
CREATE TABLE my_orders AS
SELECT $1 AS key, $3 AS status, $4 AS price, $5 AS date, $6 AS priority
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS;

SELECT * FROM my_orders LIMIT 10;
```

`$1`, `$3`, `$4`... reference columns by their **ordinal position** in `ORDERS` rather than by name (`ORDERS`' columns in position order are `o_orderkey, o_custkey, o_orderstatus, o_totalprice, o_orderdate, o_orderpriority, ...` — so `$1`=order key, `$3`=status, `$4`=price, `$5`=date, `$6`=priority). Positional references are handy for quick scripts but fragile against schema changes; prefer named columns in anything you intend to maintain.

```sql
CREATE TABLE like_orders LIKE SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS;

SELECT * FROM like_orders;   -- 0 rows, this is expected

DROP TABLE like_orders;
```

`CREATE TABLE ... LIKE` copies only the column definitions (and most constraints), never the data — useful for quickly standing up an empty table with a known shape, e.g. as a load target.

## Step 4 — Auto-Increment and Default Columns

```sql
CREATE OR REPLACE TABLE autoincDefault_demo (
    part_num integer AUTOINCREMENT,
    part_name varchar(30),
    restocking_fee number(8,2) DEFAULT 5.50
);

INSERT INTO autoincDefault_demo (part_name) VALUES ('Wheel'), ('Tires');

SELECT * FROM autoincDefault_demo;
```

**Expected:** two rows, `part_num` auto-assigned as `1` and `2`, `restocking_fee` defaulted to `5.50` for both since neither `INSERT` supplied a value.

```sql
INSERT INTO autoincDefault_demo (part_name, restocking_fee)
VALUES ('Engine Block', 25), ('Transmission', 75.50);

SELECT * FROM autoincDefault_demo;
```

**Expected:** two more rows, `part_num` continuing the sequence at `3` and `4`; `restocking_fee` uses the explicitly supplied values instead of the default, since a default only applies when a column is omitted from the `INSERT`.

## Step 5 — Views

```sql
CREATE VIEW orders_view(status, date, price) AS
    SELECT status, date, SUM(price) FROM my_orders
    GROUP BY status, date;

CREATE SECURE VIEW s_orders_view(status, date, price) AS
    SELECT status, date, SUM(price) FROM my_orders
    GROUP BY status, date;

CREATE MATERIALIZED VIEW m_orders_view(status, date, price) AS
    SELECT status, date, SUM(price) FROM my_orders
    GROUP BY status, date;
```

**Note:** a materialized view takes noticeably longer to create than the standard or secure view above it, because Snowflake has to actually compute and persist the aggregated result immediately, rather than just saving the query text.

```sql
SHOW VIEWS;
```

`SHOW VIEWS` includes `is_secure` and `is_materialized` columns you can check to identify each view's type.

## Important Lab Correction

### Original Lab

The lab has you create a materialized view (`m_orders_view`) and later a secure materialized view (`sm_view`) without any caveat.

### Recommended Approach

Before running these statements, confirm your account edition supports materialized views. If `CREATE MATERIALIZED VIEW` fails with an edition-related error, this is expected on Standard Edition — either upgrade your trial to Enterprise Edition (Snowflake trial accounts can usually be switched from account settings), or skip the materialized-view steps and read the explanation below instead of running them.

### Why

**Materialized views require Snowflake Enterprise Edition or higher.** This is an account-edition limitation, not a bug in your SQL — the original classroom account was provisioned on an edition that supports them, which is easy to forget matters once you're in your own trial. If you can't create one, the conceptual takeaway still applies: materialized views trade storage cost and Snowflake-managed background maintenance compute for read performance, versus a standard view's zero storage and full-recompute-on-every-read.

```sql
CREATE TABLE members (
    id INT, first_name VARCHAR(20),
    last_name VARCHAR(30),
    member_since DATE,
    level VARCHAR(6)
);

INSERT INTO members
VALUES
    (103, 'Barbra', 'Streisand', '2019-10-05', 'silver'),
    (95, 'Ray', 'Bradbury', '2006-06-06', 'bronze'),
    (111, 'Daenerys', 'Targaryen', '2019-02-04', 'gold'),
    (87, 'Homer', 'Simpson', '1998-03-01', 'gold');

CREATE SECURE MATERIALIZED VIEW sm_view
    AS SELECT first_name, last_name FROM members;
```

`CREATE SECURE MATERIALIZED VIEW` demonstrates the two view modifiers are not mutually exclusive — a view can be both secure (definition hidden) and materialized (result persisted) at once.

> **Note:** this `CREATE TABLE members` statement redefines `members` in the `PUBLIC` schema — a different table than the `JAGUAR_DB.JAGUAR_SCHEMA.members` table you created in Lab 02. Same name, different schema, exactly the point made in Lab 02 about names only needing to be unique within a schema. If you already have a `PUBLIC.members` from elsewhere, this `CREATE TABLE` (without `OR REPLACE`) will fail with an "already exists" error — add `OR REPLACE` if you're intentionally re-running this lab.

## Step 6 — Compare View Performance

```sql
SELECT * FROM orders_view;

ALTER WAREHOUSE JAGUAR_WH SUSPEND;
SELECT * FROM s_orders_view;

ALTER WAREHOUSE JAGUAR_WH SUSPEND;
SELECT * FROM m_orders_view;
```

**Expected relative performance:** the materialized view should be the fastest of the three (its result is precomputed, so this is close to a plain table scan), even immediately after suspending the warehouse. The standard and secure views should perform similarly to each other — both re-run the full `GROUP BY` aggregation live, since neither stores its result.

## Step 7 — Cleanup

```sql
DROP VIEW orders_view;
DROP VIEW s_orders_view;
DROP MATERIALIZED VIEW m_orders_view;
DROP MATERIALIZED VIEW sm_view;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

## Common Errors and Fixes

### `Unsupported feature 'MATERIALIZED VIEWS'`

Your account edition doesn't support materialized views — see the Lab Correction above. This isn't fixable with different SQL; it requires an edition change.

### `SQL compilation error: cannot change column comments from type VARCHAR(16777216) to VARCHAR(1000) because ...`

You'd see this if `permanent.comments` already held a value longer than 1,000 characters when you tried to narrow it — a real safeguard against silent truncation, not a bug. `DROP COLUMN` + `ADD COLUMN` gets around it, as shown in Step 2, but destroys the existing values in that column.

### `Object 'MEMBERS' already exists`

You likely already have a `members` table in whatever schema is current. Either add `OR REPLACE`, or double-check with `SELECT CURRENT_SCHEMA();` that you're not colliding with the Lab 02 `JAGUAR_SCHEMA.members` table by accident.

## Why This Matters in the Real World

Choosing transient over permanent tables for staging/ETL intermediate data is a common, deliberate cost optimization — you give up Fail-safe protection you didn't need anyway, in exchange for lower storage cost. Materialized views show up constantly in dashboards backing frequently-refreshed, expensive aggregations, where the cost of keeping the view in sync is worth paying to avoid recomputing the aggregation on every page load.

## Lab Completion Checklist

- [ ] Created and compared permanent, temporary, and transient tables
- [ ] Confirmed a temporary table is invisible from a second session
- [ ] Altered a column's type and observed the narrowing-safety behavior
- [ ] Created a table with `CREATE TABLE ... AS SELECT` using positional columns
- [ ] Created an empty table with `CREATE TABLE ... LIKE`
- [ ] Built an auto-increment column and a default-value column
- [ ] Created standard, secure, and (if edition allows) materialized views
- [ ] Compared read performance across view types
- [ ] Dropped all lab views and suspended the warehouse

## What You Should Remember

- Temporary tables are session-scoped; transient and permanent tables are not.
- `STRING`/`VARCHAR` with no length defaults to the maximum (16,777,216 characters).
- Narrowing a column's type only succeeds if no existing data would be truncated.
- `CREATE TABLE ... LIKE` copies structure only; `CREATE TABLE ... AS SELECT` copies data too.
- Materialized views require Enterprise Edition or higher and trade storage/maintenance cost for read speed.
