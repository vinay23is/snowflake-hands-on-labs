# Lab 09 — Loading and Unloading Structured Data

## What This Lab Teaches

The core data-loading pipeline: file formats, stages, and `COPY INTO` — both directions. You'll load a pipe-delimited file and a gzip-compressed version of it, load a file through Snowsight's point-and-click Load Data wizard, then unload data back out to a stage (including the output of a `JOIN`), and clean up.

> By the end of this lab, you should be able to define a reusable file format, load data from a stage with `COPY INTO`, use Snowsight's Load Data wizard for one-off loads, unload query results back to a stage, and explain the difference between a table stage, a named internal stage, and an external stage.

## Concepts Before You Start

**The load pipeline:**

```text
LOCAL FILE
    |
    v
STAGE            -- a named location holding files (internal or external)
    |
    v
FILE FORMAT      -- tells COPY INTO how to parse the file (delimiter,
    |               compression, header handling, ...)
    v
COPY INTO
    |
    v
TABLE
```

**Stage types.**
- An **internal stage** lives inside Snowflake-managed storage. Every table automatically gets its own **table stage** (referenced as `@%table_name`), and you can also create your own **named internal stage** (`@my_stage`) that isn't tied to any one table.
- An **external stage** points at a location in your own cloud storage bucket (S3, Azure Blob, GCS) that you've registered with Snowflake, along with the credentials/integration needed to read it.

**File format.** A reusable object describing how to parse a file: delimiter, compression, header rows, quoting, and how to handle mismatched column counts. You can define one once and reuse it across many `COPY INTO` statements, or supply format options inline.

**`COPY INTO` is idempotent by file.** Once a specific file has been successfully loaded into a table, re-running the same `COPY INTO` against the same stage won't reload that file again by default — Snowflake tracks load history per file for 64 days. This is why re-running a `COPY INTO` after a partial failure is generally safe.

## Objects Used in This Lab

```text
Role:        SYSADMIN
Warehouse:   JAGUAR_WH
Database:    JAGUAR_DB
Table:       REGION
File formats: MYPIPEFORMAT, MYGZIPPIPEFORMAT, MYCSVFORMAT
Stage:       mystage (named internal stage), @%region (table stage)
Data file:   data/region.tbl (this repository's substitute — see below)
```

## Environment Note — External Stage Substitution

The original lab reads `region.tbl` and `region.tbl.gz` from an **external stage** the instructor pre-created (`TRAINING_DB.TRAININGLAB.ED_STAGE`, pointing at instructor-managed AWS storage). That stage does not exist in a personal account. This repository provides [`data/region.tbl`](../data/region.tbl) — the same well-known 5-row TPC-H region reference data, pipe-delimited with a trailing delimiter per line (which is why `ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE` appears in the file format below) — and this lab uses a **named internal stage** you create yourself instead. The `COPY INTO` mechanics, file format options, and troubleshooting are identical either way; only the stage's location changes.

## Step 1 — Create the Table and File Formats

```sql
USE ROLE SYSADMIN;
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
USE WAREHOUSE JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;
USE SCHEMA JAGUAR_DB.PUBLIC;

CREATE OR REPLACE TABLE REGION (
    R_REGIONKEY NUMBER(38,0) NOT NULL,
    R_NAME      VARCHAR(25)  NOT NULL,
    R_COMMENT   VARCHAR(152)
);

CREATE OR REPLACE FILE FORMAT MYPIPEFORMAT
    TYPE = CSV
    COMPRESSION = NONE
    FIELD_DELIMITER = '|'
    FILE_EXTENSION = 'tbl'
    ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE;

CREATE OR REPLACE FILE FORMAT MYGZIPPIPEFORMAT
    TYPE = CSV
    COMPRESSION = GZIP
    FIELD_DELIMITER = '|'
    FILE_EXTENSION = 'tbl'
    ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE;
```

`ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE` matters here specifically because `region.tbl` has a trailing `|` at the end of every line — without this setting, Snowflake would interpret that trailing delimiter as the start of a 4th column that doesn't exist in the target table, and reject every row.

## Step 2 — Create a Stage and Load region.tbl

```sql
CREATE OR REPLACE STAGE region_stage
    FILE_FORMAT = MYPIPEFORMAT;
```

Upload `data/region.tbl` to this stage. From SnowSQL:

```bash
PUT file:///path/to/data/region.tbl @region_stage;
```

Or from Snowsight: **Data → Databases → JAGUAR_DB → PUBLIC → Stages → region_stage → + Files**, then select `data/region.tbl`.

```sql
LIST @region_stage;

COPY INTO REGION
FROM @region_stage
FILES = ('region.tbl')
FILE_FORMAT = (FORMAT_NAME = MYPIPEFORMAT);

SELECT * FROM REGION;
```

**Expected result:** 5 rows (`AFRICA`, `AMERICA`, `ASIA`, `EUROPE`, `MIDDLE EAST`).

## Step 3 — Load a Gzip-Compressed Version

```sql
TRUNCATE TABLE region;
```

Gzip-compress your local copy of `region.tbl` (`gzip -k region.tbl` on macOS/Linux, or any zip utility that supports plain gzip) to get `region.tbl.gz`, then upload it to the same stage. If you uploaded the plain file with `PUT ... AUTO_COMPRESS = TRUE` (the SnowSQL default), it's already stored gzip-compressed under the same stage — check with `LIST @region_stage;` first.

```sql
LIST @region_stage;

COPY INTO region
FROM @region_stage
FILES = ('region.tbl.gz')
FILE_FORMAT = (FORMAT_NAME = MYGZIPPIPEFORMAT);

SELECT * FROM region;
```

## Step 4 — Load Data Through Snowsight's Load Data Wizard

Generate a clean CSV to demonstrate the point-and-click loading path:

```sql
SELECT R_REGIONKEY, R_NAME, REPLACE(R_COMMENT, ',') AS R_COMMENT FROM region;
```

`REPLACE(R_COMMENT, ',')` strips any stray commas out of the comment text before you export to CSV — without this, a comma inside a comment could be misread as a column separator by a comma-delimited file format.

Click the download button above the results to export as CSV (5 rows, with a header). In Snowsight: **Data → Databases → JAGUAR_DB → PUBLIC → File Formats → + Create**, name it `MYCSVFORMAT`, leave the defaults (CSV type, Auto compression, comma delimiter), and create it.

Then **Data → Databases → JAGUAR_DB → PUBLIC → Tables → REGION → Load Data**: select `JAGUAR_WH` as the warehouse, upload the CSV you downloaded, choose `MYCSVFORMAT`, and under load options choose **Continue loading valid data from the file** (so a bad row doesn't block the whole load).

**Expected result:** 6 rows parsed, 5 rows loaded — the header row fails to parse as data (its `R_REGIONKEY` value is text, not numeric) and is skipped. This is expected, not something to fix — you deliberately chose to continue past errors. Query to confirm:

```sql
SELECT * FROM region;
```

**Expected result:** 10 rows total (the 5 from Step 3 plus the 5 newly loaded, since this load appended rather than replaced).

## Step 5 — Unload to a Table Stage

```sql
CREATE OR REPLACE TABLE REGION AS
SELECT * FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.REGION;

COPY INTO @%region
FROM region
FILE_FORMAT = (FORMAT_NAME = MYPIPEFORMAT);

LIST @%region;
```

`@%region` is that table's automatically-provided **table stage** — you never had to create it, and it exists for exactly this purpose (unloading a table's own data, or staging files meant only for that table's loads).

**Optional — download the unloaded file** (SnowSQL only; there's no `GET` in a plain Snowsight worksheet):

```bash
GET @%region file:///path/to/local/dir/ ;
```

```sql
REMOVE @%region;
```

## Step 6 — Unload a JOIN's Result to a Named Stage

```sql
SELECT *
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.REGION r
JOIN SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.NATION n ON r.r_regionkey = n.n_regionkey;

CREATE OR REPLACE STAGE mystage;

COPY INTO @mystage FROM (
    SELECT * FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.REGION r
    JOIN SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.NATION n ON r.r_regionkey = n.n_regionkey
);

LIST @mystage;
```

`COPY INTO @stage FROM (<query>)` unloads a query's result set directly — it doesn't have to be a plain `SELECT * FROM table`, which is worth remembering any time you need to export a derived/joined dataset rather than a raw table.

```sql
REMOVE @mystage;
DROP STAGE mystage;
```

## Step 7 — Cleanup

```sql
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

## Common Errors and Fixes

### `Number of columns in file (4) does not match that of the corresponding table (3)`

You forgot `ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE` in the file format, and `region.tbl`'s trailing `|` is being read as an extra empty 4th column. Add that option (as shown in Step 1) or strip the trailing delimiter from the file.

### `File 'region.tbl' was not found` on `COPY INTO`

The file hasn't been uploaded to the stage yet, or was uploaded with a different name/compression than what you specified in `FILES = (...)`. Run `LIST @region_stage;` first to see exactly what's there — the actual filename shown (possibly with a `.gz` suffix if auto-compressed) must match what you reference.

### Numeric column error on the header row during the Load Data wizard

Expected — see Step 4. Choosing "Continue loading valid data" causes the header row to fail and be skipped while the 5 real data rows load successfully.

### `GET`/`PUT` don't work in a Snowsight worksheet

Correct — these are SnowSQL/driver-only commands. Use the **+ Files** stage upload button and the results-pane download button in Snowsight for the UI equivalent, as covered in [Lab 03](03-lab-03-snowsql.md).

## Why This Matters in the Real World

`COPY INTO` with a well-defined file format is the backbone of almost every Snowflake ingestion pipeline — whether files land via a scheduled `PUT`, an external stage fed by an S3 event, or a partner's data-sharing pipeline. Being deliberate about `ERROR_ON_COLUMN_COUNT_MISMATCH` and load-error handling here is exactly the kind of decision that determines whether a production load pipeline fails loudly (safe) or silently drops rows (dangerous) when it hits malformed input.

## Lab Completion Checklist

- [ ] `REGION` table and both pipe-delimited file formats created
- [ ] `region.tbl` loaded from a stage with `COPY INTO`
- [ ] Gzip-compressed version loaded successfully
- [ ] Load Data wizard used to load a CSV export, with the header-row error understood
- [ ] Table stage (`@%region`) used to unload data
- [ ] Named stage (`mystage`) used to unload a `JOIN` result
- [ ] Stages cleaned up (`REMOVE`, `DROP STAGE`)
- [ ] Warehouse resized to XSmall and suspended

## What You Should Remember

- The load pipeline is always file → stage → file format → `COPY INTO` → table.
- Every table has an automatic table stage (`@%table_name`); named stages (`@stage_name`) exist independently of any one table.
- `ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE` is needed for files with a trailing delimiter creating a phantom extra column.
- `GET`/`PUT` require SnowSQL or another driver — there's no SQL equivalent runnable from a plain Snowsight worksheet.
- `COPY INTO @stage FROM (<query>)` can unload any query result, not just a raw table.
