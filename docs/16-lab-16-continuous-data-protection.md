# Lab 16 — Continuous Data Protection

## What This Lab Teaches

Snowflake's data-protection features: zero-copy cloning, `DROP`/`UNDROP`, and Time Travel queries (`BEFORE`/statement ID). You'll clone a large table almost instantly, prove that a clone is independent of its source, accidentally-on-purpose drop a table and recover it, and recover data to a point before a specific statement ran.

> By the end of this lab, you should be able to create a zero-copy clone and explain why it's fast regardless of table size, recover a dropped table with `UNDROP`, query a table's state at a point in the past, and understand what happens when Time Travel and `UNDROP` interact with object-naming conflicts.

## Concepts Before You Start

**Zero-copy cloning.** `CREATE TABLE x CLONE y` doesn't copy any data — it creates a new table that initially points at the exact same underlying micro-partitions as the source. This is why cloning even a multi-billion-row table completes almost instantly. Once either the clone or the original is modified, Snowflake's storage layer transparently starts tracking the divergence (new/changed micro-partitions only) — you never manage this yourself.

**Time Travel.** Snowflake retains historical versions of table data for a retention period (1 day by default for Standard Edition, configurable up to 90 days on Enterprise Edition+) even after `UPDATE`/`DELETE`/`DROP` operations. You can query "as of" a past point using `AT`, `BEFORE`, or `OFFSET`, referencing either a timestamp or a specific statement/query ID.

**Fail-safe.** After Time Travel's retention period ends, Snowflake still keeps a further 7-day, Snowflake-operated-only recovery window called Fail-safe — but you cannot query or restore from Fail-safe yourself; it requires contacting Snowflake support, and it exists as a last-resort disaster recovery mechanism, not a self-service tool. This lab only exercises Time Travel, which you fully control yourself.

**`UNDROP`.** Reverses a `DROP` (table, schema, or database) as long as it's still within the Time Travel retention window and no object with the same name currently exists in that location.

## Objects Used in This Lab

```text
Role:      SYSADMIN
Warehouse: JAGUAR_WH
Database:  JAGUAR_DB
Tables:    lineitem_copy, lineitem_clone, testdrop, testdrop_restored,
           loaddata1/loaddata2/loaddata3
Reference: SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.LINEITEM (see Environment Note)
```

## Environment Note

The original lab clones `TRAINING_DB.TRAININGLAB.LINEITEM` — a large table in the classroom-only shared database. This repository substitutes `SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.LINEITEM` (≈6 million rows), which is more than large enough to make the "cloning is instant regardless of size" point without the multi-billion-row wait time some `TRAINING_DB` copies would involve.

## Step 1 — Zero-Copy Clone

```sql
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;

USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
USE DATABASE JAGUAR_DB;
USE SCHEMA PUBLIC;

CREATE TABLE lineitem_copy AS
SELECT * FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.LINEITEM;

CREATE TABLE lineitem_clone
    CLONE lineitem_copy;

SELECT COUNT(*) FROM lineitem_copy;
SELECT COUNT(*) FROM lineitem_clone;
```

**Expected result:** identical row counts, and `CREATE TABLE ... CLONE` should return almost instantly regardless of how many millions of rows `lineitem_copy` holds — this is the entire point of zero-copy cloning.

## Step 2 — Prove Independence

```sql
INSERT INTO lineitem_copy (l_comment, l_shipdate) VALUES
    ('Insert 1 into COPY', '2020-01-01'),
    ('Insert 2 into COPY', '2020-01-02'),
    ('Insert 3 into COPY', '2020-01-03'),
    ('Insert 4 into COPY', '2020-01-04'),
    ('Insert 5 into COPY', '2020-01-05');

SELECT l_comment, l_shipdate
FROM lineitem_copy
WHERE l_shipdate > '2019-12-31';
```

```sql
SELECT l_comment, l_shipdate
FROM lineitem_clone
WHERE l_shipdate > '2019-12-31';
```

**Expected result:** zero rows from `lineitem_clone` — the clone never sees rows inserted into `lineitem_copy` after the clone was created, confirming they are fully independent tables from that moment forward, not a live view onto the same data.

```sql
INSERT INTO lineitem_clone (l_comment, l_shipdate) VALUES
    ('Insert 6 into CLONE', '2020-01-01'),
    ('Insert 7 into CLONE', '2020-01-02'),
    ('Insert 8 into CLONE', '2020-01-03'),
    ('Insert 9 into CLONE', '2020-01-04'),
    ('Insert 10 into CLONE', '2020-01-05');

SELECT l_comment, l_shipdate
FROM lineitem_clone
WHERE l_shipdate > '2019-12-31';

SELECT l_comment, l_shipdate
FROM lineitem_copy
WHERE l_shipdate > '2019-12-31';
```

**Expected result:** each table now shows only the rows inserted directly into it — 5 in `lineitem_copy`, 5 in `lineitem_clone`, with no overlap.

```sql
SELECT l_comment, l_shipdate
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.LINEITEM
WHERE l_shipdate > '2019-12-31';
```

**Expected result:** these rows shouldn't appear here either — none of your inserts ever touched the original shared sample table (and in fact, `SNOWFLAKE_SAMPLE_DATA` is a read-only share you couldn't write to even if you tried).

```sql
SELECT a.l_comment AS comment_copy, a.l_shipdate AS shipdate_copy,
    b.l_comment AS comment_clone, b.l_shipdate AS shipdate_clone
FROM lineitem_copy a
JOIN lineitem_clone b ON a.l_shipdate = b.l_shipdate
WHERE a.l_shipdate > '2019-12-30';
```

This join matches rows by shared `l_shipdate` values (`2020-01-01` through `2020-01-05` exist in both tables, just with different `l_comment` text) — a concrete illustration that both tables now hold genuinely separate data, even where their shipdates coincide.

## Step 3 — UNDROP a Table

```sql
CREATE TABLE testdrop (c1 NUMBER);

SHOW TABLES HISTORY;
```

**Expected result:** `testdrop`'s `dropped_on` column is `NULL` — it hasn't been dropped.

```sql
DROP TABLE testdrop;

SELECT * FROM testdrop;
```

**Expected result:** the `SELECT` fails with an object-not-found error — this is expected, not a bug; you just dropped it.

```sql
SHOW TABLES HISTORY;
```

**Expected result:** `testdrop`'s `dropped_on` column is now populated with a timestamp.

```sql
UNDROP TABLE testdrop;

SELECT * FROM testdrop;
```

**Expected result:** succeeds — the table (with all its data as of the moment it was dropped) is back.

## Step 4 — Recover to a Time Before a Change

```sql
INSERT INTO testdrop VALUES (1000), (2000), (3000), (4000);

SELECT * FROM testdrop;
```

**Expected result:** 4 rows.

```sql
DELETE FROM testdrop WHERE c1 IN (2000, 3000);

SELECT * FROM testdrop;
```

**Expected result:** 2 rows remain (`1000`, `4000`).

Navigate to **Activity → Query History**, find the `DELETE` statement you just ran, and copy its Query ID (or capture it from your worksheet's results pane immediately after running the `DELETE`).

```sql
SELECT *
FROM testdrop BEFORE (STATEMENT => '<query_id_of_the_delete>');
```

**Expected result:** all 4 original rows, as they existed immediately before that specific `DELETE` executed — `BEFORE (STATEMENT => ...)` reconstructs the table's state at the instant just prior to that statement.

```sql
CREATE TABLE testdrop_restored
CLONE testdrop BEFORE (STATEMENT => '<query_id_of_the_delete>');

SELECT * FROM testdrop_restored;
```

**Expected result:** 4 rows — you've now materialized that historical state into a brand-new, independent table (combining Time Travel with zero-copy cloning: `CLONE ... BEFORE (...)` clones from a past point in time, not just the present).

```sql
SELECT * FROM testdrop_restored
LEFT JOIN testdrop ON testdrop.c1 = testdrop_restored.c1;
```

**Expected result:** the two deleted rows (`2000`, `3000`) show up with `NULL` in every `testdrop`-side column — a `LEFT OUTER JOIN` illustrating exactly which rows exist in the restored table but not in the current, already-deleted-from table.

```sql
DROP TABLE testdrop;

SELECT * FROM testdrop;
```

**Expected result:** the final `SELECT` fails — `testdrop` was just dropped again, deliberately, setting up the next step.

## Step 5 — Object-Naming Constraints

```sql
CREATE TABLE loaddata1 (c1 NUMBER);

INSERT INTO LoadData1 VALUES (1111), (2222), (3333), (4444);

SELECT * FROM loaddata1;
```

(Snowflake's unquoted identifiers are case-insensitive, so `LoadData1` and `loaddata1` refer to the same table throughout this step.)

```sql
DROP TABLE loaddata1;
SELECT * FROM loaddata1;
```

**Expected result:** the `SELECT` fails — dropped.

```sql
CREATE TABLE loaddata1 (c1 NUMBER);
INSERT INTO loaddata1 VALUES (777), (888), (999);
```

This is a **second, brand-new** `loaddata1` — same name, structurally similar, but Snowflake internally tracks it as a distinct object "iteration" from the first one, which still exists in Time Travel as a dropped object.

```sql
DROP TABLE loaddata1;
CREATE TABLE loaddata1 (c1 NUMBER);
```

Now there's a **third** iteration — empty this time — actively occupying the name `loaddata1`, while two earlier dropped iterations of the same name sit in Time Travel.

```sql
UNDROP TABLE loaddata1;
```

**Expected result:** this fails. **You cannot `UNDROP` onto a name that's currently in use** — the active (third) `loaddata1` is occupying that name right now, so there's nowhere for an undropped iteration to land.

```sql
SHOW TABLES HISTORY;
```

**Expected result:** multiple `loaddata1` entries, differing by `dropped_on` timestamp (`NULL` for the currently active third iteration, populated for the two dropped ones).

```sql
ALTER TABLE loaddata1 RENAME TO loaddata3;
UNDROP TABLE loaddata1;
```

Renaming the active table out of the way frees up the name `loaddata1` for `UNDROP` to restore into. **Expected result:** this restores the **second** iteration (the one containing `777, 888, 999`) — `UNDROP` always recovers the most recently dropped iteration of a given name.

```sql
SELECT * FROM loaddata1;
```

**Expected result:** `777, 888, 999`.

```sql
ALTER TABLE loaddata1 RENAME TO loaddata2;
UNDROP TABLE loaddata1;

SELECT * FROM loaddata1;
```

**Expected result:** now the **first** iteration (`1111, 2222, 3333, 4444`) is restored — the same rename-then-undrop pattern peels back one more layer of history.

```sql
SELECT * FROM loaddata1;
SELECT * FROM loaddata2;
SELECT * FROM loaddata3;

SHOW TABLES HISTORY;
```

**Expected result:** all three iterations now coexist as separate, independently named, fully active tables — `loaddata1` (first iteration, 4 rows), `loaddata2` (second iteration, 3 rows), `loaddata3` (third iteration, 0 rows) — each recovered from Time Travel via the rename-then-`UNDROP` pattern.

## Step 6 — Cleanup

```sql
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

Consider also dropping `lineitem_copy`, `lineitem_clone`, `testdrop_restored`, `loaddata1`, `loaddata2`, and `loaddata3` if you don't want them lingering — none are depended on by later labs.

## Common Errors and Fixes

### `UNDROP` fails with "already exists"

Exactly the scenario in Step 5 — an active object currently occupies that name. Rename the active object first, then `UNDROP`.

### `Time travel data is not available for table 'X'`

Either the table's Time Travel retention period has already elapsed (1 day by default on Standard Edition), or you're referencing a statement/timestamp outside that window. Check `SHOW PARAMETERS LIKE 'DATA_RETENTION_TIME_IN_DAYS';` for the table/account's current retention setting.

### `Object does not exist` when querying `BEFORE (STATEMENT => '<id>')`

Double-check you copied the exact Query ID of the specific statement that changed the data you want to look behind — a typo'd or wrong query ID (e.g., from a `SELECT` instead of the `DELETE`) is the most common cause.

### Row counts after `UNDROP` don't match what you expect

Re-run `SHOW TABLES HISTORY;` and check the `dropped_on` timestamps carefully — with several iterations of the same name in flight, it's easy to lose track of which iteration you're currently looking at. Cross-reference against the row counts each step's "Expected result" describes.

## Why This Matters in the Real World

Zero-copy cloning is how teams stand up realistic dev/test/staging environments from production data instantly and at effectively no incremental storage cost until the clone diverges — a workflow that would be prohibitively slow and expensive with traditional copy-based approaches on large tables. `UNDROP` and Time Travel together are the most common way to recover from the classic "someone ran an `UPDATE`/`DELETE` without a `WHERE` clause" incident — no backup restore process required, as long as you act within the retention window.

## Lab Completion Checklist

- [ ] Zero-copy clone created and its near-instant creation time observed
- [ ] Clone and source proven independent via divergent inserts
- [ ] `testdrop` dropped and recovered with `UNDROP`
- [ ] Data recovered to a point `BEFORE` a specific `DELETE` statement
- [ ] A historical state cloned into a new table with `CLONE ... BEFORE (...)`
- [ ] Object-naming constraint on `UNDROP` reproduced and resolved via rename
- [ ] All three `loaddata` iterations recovered and coexisting
- [ ] Warehouse resized to XSmall and suspended

## What You Should Remember

- Zero-copy cloning is near-instant regardless of table size because it doesn't copy data up front — divergence is tracked automatically as changes happen.
- A clone is fully independent of its source the moment it's created; neither table's later changes affect the other.
- `UNDROP` restores the most recently dropped iteration of a name, and fails if that name is currently occupied by an active object.
- `BEFORE (STATEMENT => '<query_id>')` (and `AT`/`OFFSET`) let you query or clone a table's state at a specific point in the past, within its Time Travel retention window.
- Fail-safe is a Snowflake-support-only, non-self-service recovery layer that exists after Time Travel's retention window ends — it is not something you query directly.
