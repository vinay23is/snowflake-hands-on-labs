# Lab 12 — Create User-Defined Functions and Stored Procedures

## What This Lab Teaches

You'll write three kinds of custom logic: a JavaScript scalar UDF, a SQL scalar UDF, and a JavaScript stored procedure that executes SQL dynamically. This lab is also where the distinction between "a function" and "a procedure" stops being abstract.

> By the end of this lab, you should be able to write a simple UDF in both JavaScript and SQL, call it inside a `SELECT`, write a stored procedure that runs SQL internally and returns a status string, and explain when you'd reach for each.

## Concepts Before You Start

**Built-in function vs. UDF vs. stored procedure:**

```text
BUILT-IN FUNCTION      Ships with Snowflake (UPPER, SUM, IFF, ...).
                        Cannot be modified; always available.

USER-DEFINED FUNCTION   You define the logic. Returns a value (scalar) or
   (UDF)                 rows (table UDF). Used INSIDE a SQL statement,
                          anywhere an expression or table is allowed —
                          e.g., in a SELECT list or a FROM clause.
                          Cannot run arbitrary multi-statement procedural
                          logic or use transactions.

STORED PROCEDURE         You define the logic, often with real control
                          flow (loops, conditionals, multiple SQL
                          statements, error handling). Called with CALL,
                          not embedded inside a SELECT. Can execute DDL/DML
                          against the database as part of its own logic
                          (this is what "EXECUTE AS OWNER/CALLER" controls).
```

The simplest test: if you need to use the result inside a bigger query (`SELECT my_func(col) FROM table`), you need a UDF. If you need to *do things* — run several statements, branch based on results, alter warehouses — you need a stored procedure, called on its own with `CALL`.

**Language choice.** Both UDFs and stored procedures in this lab use JavaScript, which was Snowflake's original procedural language and is still fully supported. Snowflake now also supports **Snowflake Scripting** (a SQL-native procedural extension) and **Python** for UDFs and stored procedures, which many teams prefer today for readability and for reusing existing Python logic — but JavaScript remains valid, and understanding it is worthwhile since a lot of existing production code (and this lab) is written in it.

## Objects Used in This Lab

```text
Role:      SYSADMIN
Warehouse: JAGUAR_WH
Database:  JAGUAR_DB
Function:  Convert2Meters, order_cnt
Procedure: ChangeWHSize
```

## Step 1 — A JavaScript Scalar UDF

```sql
USE ROLE SYSADMIN;
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
USE WAREHOUSE JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;
USE SCHEMA JAGUAR_DB.PUBLIC;

CREATE OR REPLACE FUNCTION Convert2Meters(lengthInput DOUBLE, InputScale STRING)
    RETURNS DOUBLE
    LANGUAGE javascript
    AS
    $$
    /*
    *  convert English measurements to meters
    */
    var scale_UC = INPUTSCALE.toUpperCase();
    switch(scale_UC) {
        case 'INCH':
            return (LENGTHINPUT * 0.0254);
        case 'FEET':
            return (LENGTHINPUT * 0.3048);
        case 'YARD':
            return (LENGTHINPUT * 0.9144);
        default:
            return null;
    }
    $$;

SELECT Convert2Meters(10, 'yard');
```

**Why the JavaScript body references `INPUTSCALE` (all caps) even though the SQL parameter is named `InputScale`:** Snowflake's SQL layer is case-insensitive and folds unquoted parameter names to uppercase before handing them to the JavaScript engine; JavaScript itself *is* case-sensitive, so inside the `$$ ... $$` body you must reference the uppercased version of each parameter name, not whatever mixed case you wrote in the `CREATE FUNCTION` signature.

**Expected result:** `Convert2Meters(10, 'yard')` returns `9.144` (10 yards × 0.9144 meters/yard).

## Step 2 — A SQL Scalar UDF

```sql
CREATE OR REPLACE FUNCTION order_cnt(custkey NUMBER(38,0))
    RETURNS NUMBER(38,0)
    AS
    $$
        SELECT COUNT(1) FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS WHERE o_custkey = custkey
    $$;

SELECT c_name, c_address, order_cnt(c_custkey)
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.CUSTOMER LIMIT 10;
```

A SQL UDF's body is itself a SQL statement (here, a `SELECT` returning one aggregate value) — no `LANGUAGE` clause is needed because SQL is the default. Snowflake calls this function once per row of the outer query, substituting that row's `c_custkey` in as the `custkey` parameter — worth knowing this can be relatively expensive at scale (one sub-query execution per outer row) compared to writing the equivalent as a single `JOIN` with `GROUP BY`, which a query optimizer can execute far more efficiently. UDFs like this are convenient for readability on small result sets; for large-scale production reporting, prefer a set-based `JOIN`/`GROUP BY` formulation where possible.

## Step 3 — A JavaScript Stored Procedure

```sql
CREATE OR REPLACE PROCEDURE ChangeWHSize(wh_name STRING, wh_size STRING)
    RETURNS STRING
    LANGUAGE javascript
    STRICT
    EXECUTE AS OWNER
    AS
    $$
    /*
    *  Change the named warehouse to a new size if the new size is LARGE or smaller
    */
    var wh_size_UC = WH_SIZE.toUpperCase();
    switch(wh_size_UC) {
        case 'XSMALL':
        case 'SMALL':
        case 'MEDIUM':
        case 'LARGE':
            break;
        case 'XLARGE':
        case 'X-LARGE':
        case 'XXLARGE':
        case 'X2LARGE':
        case '2X-LARGE':
        case 'XXXLARGE':
        case 'X3LARGE':
        case '3X-LARGE':
        case 'X4LARGE':
        case '4X-LARGE':
            return "Size: " + WH_SIZE + " is too large";
        default:
            return "Size: " + WH_SIZE + " is not valid";
    }

    var sql_command =
        "ALTER WAREHOUSE IF EXISTS " + WH_NAME + " SET WAREHOUSE_SIZE = " + WH_SIZE;
    try {
        snowflake.execute({sqlText: sql_command});
        return "Succeeded.";
    } catch (err) {
        return "Failed: " + err;
    }
    $$;
```

`STRICT` means the procedure returns `NULL` immediately (without running the body) if any argument is `NULL`, rather than having to handle `NULL` inputs manually. `EXECUTE AS OWNER` means the procedure runs with the privileges of whoever *owns* the procedure, not whoever calls it — useful for giving a broader set of users the ability to perform a narrowly-scoped privileged action (resizing a warehouse) without granting them warehouse-management privileges directly. The alternative, `EXECUTE AS CALLER`, runs with the caller's own privileges instead — meaning the caller would need `ALTER WAREHOUSE` rights themselves.

`snowflake.execute({sqlText: sql_command})` is how JavaScript procedure code runs SQL: it builds a SQL string dynamically (here, interpolating the warehouse name and size) and executes it, wrapped in a `try/catch` so a failure returns a readable message instead of crashing the whole call.

```sql
CALL ChangeWHSize('JAGUAR_WH', 'small');

CALL ChangeWHSize('JAGUAR_WH', 'XLARGE');
```

**Expected results:** the first call resizes `JAGUAR_WH` to Small and returns `'Succeeded.'`. The second call matches the `'too large'` branch of the `switch` statement and returns `"Size: XLARGE is too large"` **without ever running the `ALTER WAREHOUSE` statement** — the size validation happens before any SQL is built or executed.

## Step 4 — Cleanup

```sql
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

## Common Errors and Fixes

### `ReferenceError: inputScale is not defined` inside the JavaScript body

You referenced a parameter using its original mixed-case spelling instead of the uppercased version Snowflake passes to the JavaScript runtime. Use `INPUTSCALE`, not `inputScale` or `InputScale`, inside the `$$ ... $$` block (see Step 1's explanation).

### `CALL ChangeWHSize(...)` returns `"Failed: ..."` even with a valid size

Check that `wh_name` actually exists and that the role executing the procedure (owner, given `EXECUTE AS OWNER`) has `MODIFY`/`OPERATE` privileges on that warehouse. The `try/catch` in the procedure surfaces the underlying SQL error message inside the returned string — read it for specifics.

### `SQL compilation error` when calling the SQL UDF `order_cnt`

Make sure you're not accidentally shadowing the parameter name `custkey` with a column also named `custkey` in an ambiguous way — the UDF as written filters `WHERE o_custkey = custkey`, relying on Snowflake to resolve `custkey` as the function parameter since there's no `custkey` column in `ORDERS` itself (`ORDERS` has `o_custkey`), but this kind of same-name parameter/column pattern is worth double-checking if you extend the function.

## Why This Matters in the Real World

UDFs are how teams encapsulate reusable business logic (unit conversions, custom scoring, PII-masking transformations) directly at the SQL layer so every query benefits without copy-pasting expressions. Stored procedures with `EXECUTE AS OWNER` are a common way to expose a narrow, safe administrative action (like resizing a warehouse within approved bounds, as this lab does) to a broader set of users than would otherwise have the underlying privilege — a real least-privilege pattern, not just a lab exercise.

## Lab Completion Checklist

- [ ] JavaScript scalar UDF (`Convert2Meters`) created and called
- [ ] SQL scalar UDF (`order_cnt`) created and called against real data
- [ ] JavaScript stored procedure (`ChangeWHSize`) created with `EXECUTE AS OWNER`
- [ ] Procedure called with both a valid and an invalid warehouse size
- [ ] Warehouse resized to XSmall and suspended

## What You Should Remember

- UDFs return a value usable inside a `SELECT`; stored procedures are invoked with `CALL` and can run multi-statement procedural logic.
- JavaScript UDF/procedure bodies see all parameter names uppercased, regardless of how you cased them in the `CREATE` signature.
- `STRICT` short-circuits on any `NULL` input; `EXECUTE AS OWNER` vs. `CALLER` controls whose privileges a procedure runs with.
- `snowflake.execute({sqlText: ...})` is how JavaScript procedure code runs dynamically built SQL.
- SQL UDFs called per-row can be less efficient at scale than an equivalent set-based `JOIN`/`GROUP BY`.
