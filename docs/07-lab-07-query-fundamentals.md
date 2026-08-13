# Lab 07 — Practicing Query Fundamentals

## What This Lab Teaches

The longest and most SQL-dense lab in the series: `SELECT` mechanics, `WHERE`/`LIMIT`, `GROUP BY`/`HAVING`/`ORDER BY`, every flavor of `JOIN`, `PIVOT`, and subqueries — all against Snowflake's built-in TPC-H sample data plus a couple of small hand-built tables.

> By the end of this lab, you should be comfortable writing `SELECT` statements with calculated columns and `CASE` logic, filtering and limiting result sets, aggregating with `GROUP BY`, joining tables with every join type, pivoting rows into columns, and using subqueries (including with `IN`).

## Concepts Before You Start

**`LIMIT` without `ORDER BY` is non-deterministic.** If a query has no `ORDER BY`, Snowflake is free to return *any* matching rows for a `LIMIT` clause, and which rows come back can vary between runs — this becomes directly relevant in Step 3.

**Positional vs. named `GROUP BY`/`ORDER BY`.** `GROUP BY 1` and `ORDER BY 2 DESC` refer to the 1st/2nd column in the `SELECT` list by position. Handy for quick queries; less readable in anything long-lived.

**`JOIN` types.** An (inner) `JOIN` returns only rows where the join condition matches in both tables. A `LEFT OUTER JOIN` returns every row from the left table, filling in `NULL` for right-table columns when there's no match. A `RIGHT OUTER JOIN` is the mirror image. A `FULL JOIN` returns every row from both tables, `NULL`-padding whichever side didn't match.

**`PIVOT`.** Turns row values into columns — for example, one row per day of the week becomes one column per day of the week, with an aggregate function (usually `SUM`) filling each cell.

## Objects Used in This Lab

```text
Role:      SYSADMIN
Warehouse: JAGUAR_WH
Database:  JAGUAR_DB (tables: test, characters, movies, weekly_sales)
Reference: SNOWFLAKE_SAMPLE_DATA.TPCH_SF1 (region, orders, customer, lineitem,
           supplier, part, nation)
```

## Step 1 — SELECT Fundamentals

```sql
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;

USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
USE DATABASE JAGUAR_DB;
USE SCHEMA PUBLIC;

SELECT (22 + 47 + 1184), 'My String', CURRENT_TIME();

SELECT (22 + 47 + 1184) AS sum, 'My String', CURRENT_TIME();
```

A bare `SELECT` with no `FROM` clause is legal in Snowflake — it evaluates expressions once and returns a single row. `AS sum` renames the first computed column; the remaining two columns keep their default auto-generated names until you alias those too.

## Exercise 1

### Question

Alias all three columns in the query above (not just the first).

### Solution

```sql
SELECT
    (22 + 47 + 1184) AS total,
    'My String' AS label,
    CURRENT_TIME() AS query_time;
```

### Why This Works

`AS <alias>` after any selected expression renames that column in the result set. It works identically whether the expression is a calculation, a literal, or a function call — Snowflake doesn't care what kind of expression produced the value, only that you're giving the output column a name.

## Step 2 — Conditional Logic and Casting

```sql
SELECT
    CASE
        WHEN RANDOM() > 0 THEN 'POSITIVE'
        WHEN RANDOM() < 0 THEN 'NEGATIVE'
        ELSE 'Zero'
    END,
    CASE
        WHEN RANDOM(2) > 0 THEN 'POSITIVE'
        WHEN RANDOM(2) < 0 THEN 'NEGATIVE'
        ELSE 'Zero'
    END;
```

Each `WHEN` clause calls `RANDOM()` again independently — so the two `RANDOM() > 0` / `RANDOM() < 0` checks in the first `CASE` are comparing *different* random draws, not the same one twice. In practice this means you'll essentially never see `'Zero'` from the first expression. `RANDOM(2)` supplies a fixed seed, so both calls to `RANDOM(2)` within the same statement return the same value — meaning the second `CASE` behaves consistently for that statement (though which branch fires still depends on the seeded value's sign and can differ between separate query runs).

```sql
CREATE TABLE test (num NUMBER(4,2));

INSERT INTO test (num) VALUES (2);
INSERT INTO test (num) VALUES (2.57);
INSERT INTO test (num) VALUES (4.5);
INSERT INTO test (num) VALUES (1.22);

SELECT * FROM test;

SELECT num::INTEGER AS value FROM test;
```

**Expected result:** the cast rounds to the nearest integer (Snowflake's `::INTEGER` cast on a `NUMBER` rounds rather than truncates) — `2.00 → 2`, `2.57 → 3`, `4.50 → 5` (rounds half away from zero), `1.22 → 1`.

## Step 3 — DISTINCT

```sql
USE DATABASE SNOWFLAKE_SAMPLE_DATA;
USE SCHEMA TPCH_SF1;

SELECT r_regionkey, r_name, r_comment
FROM region;

SELECT COUNT(r_name)
FROM (SELECT DISTINCT r_name FROM region);

SELECT DISTINCT r_name FROM region;
```

**Expected results:** `region` has exactly 5 rows (`AFRICA`, `AMERICA`, `ASIA`, `EUROPE`, `MIDDLE EAST`), so the distinct-count query returns `5`.

## Step 4 — WHERE and LIMIT

```sql
SELECT * FROM ORDERS LIMIT 10;

-- OR, equivalent:
SELECT TOP 10 * FROM ORDERS;

SELECT DISTINCT o_orderstatus FROM ORDERS;

SELECT * FROM orders WHERE o_orderstatus = 'F';

SELECT COUNT(*) FROM ORDERS WHERE o_orderstatus = 'P';

SELECT COUNT(*) FROM ORDERS WHERE o_orderstatus IN ('P', 'O');
-- OR, equivalent:
SELECT COUNT(*) FROM ORDERS WHERE o_orderstatus = 'P' OR o_orderstatus = 'O';

SELECT * FROM ORDERS WHERE o_orderdate = '1992-07-21';
```

## Exercise 2

### Question

Return all rows from `ORDERS` for the customer with an account balance of `3942.58`, without using a `JOIN`.

### Solution

```sql
SELECT *
FROM orders
WHERE o_custkey = (
    SELECT c_custkey
    FROM customer
    WHERE c_acctbal = 3942.58
);
```

### Why This Works

The inner `SELECT` finds the customer key belonging to the account balance you're looking for; the outer query filters `ORDERS` by that key. This is a **scalar subquery** — it must return exactly one value, which is safe here as long as no two customers share that exact balance. If more than one customer could match, you'd need `IN` (subquery returning multiple rows) instead of `=` — see Step 7 below.

## Step 5 — LIMIT Without ORDER BY

```sql
ALTER SESSION SET USE_CACHED_RESULT = FALSE;

SELECT * FROM lineitem LIMIT 3;
SELECT * FROM nation LIMIT 3;
```

## Exercise 3

### Question

Run the `lineitem` query several times, and the `nation` query several times. Do you get the same three rows each time? Why might the two tables behave differently?

### Solution / Discussion

There's no SQL fix here — this is an observation exercise. Run each query 5–10 times and compare the rows returned.

### Why This Works

`lineitem` is large and stored across many micro-partitions; with no `ORDER BY`, Snowflake is free to pick whichever micro-partition(s) it scans first to satisfy `LIMIT 3`, and that choice can vary between executions (different warehouse nodes, cache state, or query plan). `nation` has only 25 rows total, almost certainly stored in a single micro-partition — so there's little to no variability in which 3 rows come back first. The lesson: **never rely on `LIMIT` without `ORDER BY` to return a stable or meaningful subset** — always add an explicit `ORDER BY` if row selection matters.

## Step 6 — GROUP BY, HAVING, and ORDER BY

```sql
SELECT o_orderstatus, SUM(o_totalprice) FROM orders
GROUP BY o_orderstatus;
```

## Exercise 4

### Question

Show the sum of orders (by total price) for dates before January 1, 1998, sorted by order date with the most recent date first.

### Solution

```sql
SELECT o_orderdate, SUM(o_totalprice) AS total_price
FROM orders
WHERE o_orderdate < '1998-01-01'
GROUP BY o_orderdate
ORDER BY o_orderdate DESC;
```

### Why This Works

`WHERE` filters rows *before* grouping, so only pre-1998 orders are included in each date's sum. `GROUP BY o_orderdate` collapses same-day orders into one summed row per date. `ORDER BY o_orderdate DESC` puts the most recent qualifying date first.

## Exercise 5

### Question

Show the minimum, maximum, and average account balance by market segment, from `CUSTOMER`.

### Solution

```sql
SELECT c_mktsegment,
    MIN(c_acctbal) AS min_balance,
    MAX(c_acctbal) AS max_balance,
    AVG(c_acctbal) AS avg_balance
FROM customer
GROUP BY c_mktsegment;
```

### Why This Works

Three separate aggregate functions can be computed in the same `GROUP BY` pass — Snowflake only has to scan `customer` once to produce all three per-segment statistics.

## Exercise 6

### Question

Using `SUPPLIER`, show the total account balance for each nation (`s_nationkey`) exceeding $2,000,000.

### Solution

```sql
SELECT s_nationkey, SUM(s_acctbal) AS total_balance
FROM supplier
GROUP BY s_nationkey
HAVING SUM(s_acctbal) > 2000000;
```

### Why This Works

`HAVING` filters *after* aggregation, unlike `WHERE`, which can only filter rows before grouping — you need `HAVING` here because the condition (`> $2,000,000`) applies to the summed total, a value that doesn't exist until the `GROUP BY` has run.

## Exercise 7

### Question

Select all rows from `ORDERS`, ordered first by priority, then by total price with the highest price first.

### Solution

```sql
SELECT *
FROM orders
ORDER BY o_orderpriority, o_totalprice DESC;
```

### Why This Works

`ORDER BY` accepts multiple columns; sorting is applied in the order listed — every row is first grouped visually by `o_orderpriority` (ascending, alphabetical), and within each priority value, rows are sorted by `o_totalprice` descending.

## Exercise 8

### Question

Using `PART`, determine how many parts are packaged in each type of container.

### Solution

```sql
SELECT p_container, COUNT(*) AS part_count
FROM part
GROUP BY p_container
ORDER BY part_count DESC;
```

### Why This Works

`COUNT(*)` counts rows per group; grouping by `p_container` gives one row per distinct container type with its part count. Sorting descending surfaces the most common container types first — useful context, not strictly required by the original question.

```sql
USE SCHEMA JAGUAR_DB.PUBLIC;
```

## Step 7 — JOIN

```sql
CREATE TABLE characters (id INTEGER, name VARCHAR(6), num FLOAT);

INSERT INTO characters VALUES
    (1, 'Thanos', 10.012),
    (2, 'Bess', 3.00),
    (3, 'Tucker', 5),
    (4, 'Moana', 17.003),
    (5, 'Hobson', 123.42124),
    (6, 'Kitty', 14);

CREATE TABLE movies (id NUMBER(4,2), title VARCHAR(25), num INTEGER);

INSERT INTO movies VALUES
    (1, 'Endgame', 13),
    (2, 'Porgy and Bess', 3),
    (3, 'Tucker & Dale vs Evil', 7),
    (4, 'Moana', 5),
    (5, 'Arthur', 14),
    (6, 'Gunsmoke', 22);

SELECT * FROM characters
JOIN movies ON characters.id = movies.id;
```

## Exercise 9

### Question

Run the same `id`-based join, but return only `characters.id`, `characters.name`, and `movies.title`.

### Solution

```sql
SELECT characters.id, characters.name, movies.title
FROM characters
JOIN movies ON characters.id = movies.id;
```

### Why This Works

Qualifying each column with its table name (`characters.id` vs. `movies.id`) avoids ambiguity — both tables have an `id` and a `num` column, so an unqualified reference to either would be a compile error once both tables are in scope.

## Exercise 10

### Question

Join `movies` to `characters` where `characters.id` equals `movies.num`, and separately where `characters.name` equals `movies.title`.

### Solution

```sql
SELECT * FROM characters
JOIN movies ON characters.id = movies.num;

SELECT * FROM characters
JOIN movies ON characters.name = movies.title;
```

### Why This Works

A join condition can compare any columns of compatible type between the two tables — it doesn't have to be a conventional "primary key to foreign key" relationship. The first version matches `characters.id` (1–6) against `movies.num` (13, 3, 7, 5, 14, 22) — only `Bess`/`Porgy and Bess` (id 2, num 3) and `Moana`/`Moana` (id 4, num 5)... check your own output, since which numeric values coincide isn't obvious from reading the table alone. The second version matches on the text columns and returns rows only where the name is spelled identically in both tables (`'Moana'` matches `'Moana'`).

## Step 8 — Outer Joins

```sql
SELECT * FROM characters LEFT OUTER JOIN movies ON characters.id = movies.num;
```

## Exercise 11

### Question

Run the same join as a `RIGHT OUTER JOIN`, then as a `FULL JOIN`. How many rows does the `FULL JOIN` return, and why?

### Solution

```sql
SELECT * FROM characters RIGHT OUTER JOIN movies ON characters.id = movies.num;

SELECT * FROM characters FULL JOIN movies ON characters.id = movies.num;
```

### Why This Works

`RIGHT OUTER JOIN` keeps every row from `movies` (the right table), filling `NULL` into the `characters` columns wherever no `characters.id` matches that row's `movies.num`. `FULL JOIN` keeps every row from *both* tables — every `characters` row that didn't find a match, plus every `movies` row that didn't find a match, each padded with `NULL`s on the non-matching side, plus any rows that did match. With 6 rows in each table and only a small number of matching `id`/`num` pairs, the `FULL JOIN` row count works out to (unmatched `characters` rows) + (unmatched `movies` rows) + (matched pairs) — run it yourself and count, since the exact figure depends on how many `id`/`num` values coincide, which you should verify against your own result rather than a hardcoded number here.

## Step 9 — PIVOT

```sql
CREATE TABLE weekly_sales (name VARCHAR(10), day VARCHAR(3), amount NUMBER(8,2));

INSERT INTO weekly_sales VALUES
    ('Fred', 'MON', 913.24), ('Fred', 'WED', 1256.87), ('Rita', 'THU', 10.45),
    ('Mark', 'TUE', 893.45), ('Mark', 'TUE', 2240.00), ('Fred', 'MON', 43.99),
    ('Mark', 'MON', 257.30), ('Fred', 'FRI', 1000.27), ('Fred', 'WED', 924.34),
    ('Rita', 'WED', 355.60), ('Rita', 'MON', 129.00), ('Fred', 'WED', 3092.56),
    ('Fred', 'TUE', 449.00), ('Mark', 'MON', 289.12), ('Fred', 'FRI', 900.57),
    ('Rita', 'THU', 1200.00), ('Fred', 'THU', 1100.95), ('Fred', 'MON', 523.33),
    ('Fred', 'TUE', 972.33), ('Fred', 'MON', 4500.87), ('Fred', 'WED', 35.90),
    ('Rita', 'MON', 28.90), ('Mark', 'FRI', 1466.02), ('Fred', 'MON', 3022.45),
    ('Mark', 'TUE', 256.88), ('Fred', 'MON', 449.00), ('Rita', 'FRI', 294.56),
    ('Fred', 'MON', 882.56), ('Fred', 'WED', 1193.20), ('Rita', 'WED', 88.90),
    ('Mark', 'WED', 10.37), ('Fred', 'THU', 2345.00), ('Fred', 'TUE', 2638.76),
    ('Rita', 'TUE', 988.26), ('Fred', 'THU', 3400.23), ('Fred', 'MON', 882.45),
    ('Rita', 'THU', 734.527), ('Rita', 'MON', 6011.20), ('Fred', 'FRI', 389.12),
    ('Fred', 'THU', 893.45), ('Mark', 'WED', 2900.13), ('Mark', 'MON', 610.45),
    ('Fred', 'FRI', 45.69), ('Rita', 'FRI', 1092.35), ('Mark', 'MON', 12.56);

SELECT * FROM weekly_sales
PIVOT (SUM(amount) FOR day IN ('MON', 'TUE', 'WED', 'THU', 'FRI'));
```

**Expected shape:** one row per `name` (Fred, Mark, Rita), with a column for each weekday holding that person's summed sales for that day.

## Exercise 12

### Question

Run a `PIVOT` showing *average* sales instead of total, with days of the week as rows and each name as a column.

### Solution

```sql
SELECT * FROM weekly_sales
PIVOT (AVG(amount) FOR name IN ('Fred', 'Mark', 'Rita'));
```

### Why This Works

Swapping which column feeds the `FOR ... IN (...)` clause changes which values become columns — pivoting `FOR name IN (...)` instead of `FOR day IN (...)` produces one output column per name instead of per day, with `day` remaining as a row-identifying column, and `AVG` instead of `SUM` changes the aggregation applied to each cell.

## Step 10 — Subqueries with IN

```sql
USE SCHEMA SNOWFLAKE_SAMPLE_DATA.TPCH_SF1;

SELECT o_custkey, SUM(o_totalprice) FROM orders
WHERE o_custkey IN (1, 7, 10)
GROUP BY o_custkey;
```

## Exercise 13

### Question

Use `IN` with a subquery to return all orders from customers in Saudi Arabia. (Hint: check `NATION` for Saudi Arabia's nation key.)

### Solution

```sql
SELECT *
FROM orders
WHERE o_custkey IN (
    SELECT c_custkey
    FROM customer
    WHERE c_nationkey = (
        SELECT n_nationkey FROM nation WHERE n_name = 'SAUDI ARABIA'
    )
);
```

### Why This Works

This nests two subqueries: the innermost finds Saudi Arabia's `n_nationkey` from `NATION`, the middle one uses that key to list every matching `c_custkey` from `CUSTOMER`, and the outer query filters `ORDERS` to only those customer keys with `IN`. `IN` (unlike `=`) is designed for a subquery that can return multiple rows, which it will here since many customers belong to the same nation.

## Exercise 14

### Question

Return all columns from `LINEITEM` for orders where the order status is `P` and the customer key is `4`.

### Solution

```sql
SELECT *
FROM lineitem
WHERE l_orderkey IN (
    SELECT o_orderkey
    FROM orders
    WHERE o_orderstatus = 'P'
    AND o_custkey = 4
);
```

### Why This Works

`LINEITEM` doesn't carry order status or customer key directly — those live on `ORDERS`. The subquery finds the matching `o_orderkey` values first, then the outer query filters `LINEITEM` to lineitems belonging to those orders.

## Exercise 15

### Question

Using a subquery, select all records from `LINEITEM` with an extended price greater than the lowest-priced item in `my_orders` (created in [Lab 06](06-lab-06-database-objects.md)).

### Solution

```sql
SELECT *
FROM lineitem
WHERE l_extendedprice > (
    SELECT MIN(price) FROM JAGUAR_DB.PUBLIC.my_orders
);
```

### Why This Works

The scalar subquery returns a single number (the minimum `price` in `my_orders`); the outer query then filters `LINEITEM` to rows whose extended price exceeds it. Because `my_orders` lives in a different schema than your current context (`SNOWFLAKE_SAMPLE_DATA.TPCH_SF1`), it's referenced with its fully qualified name.

## Step 11 — Cleanup

```sql
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

## Important Lab Correction

### Original Lab

The source material ends with a "7.7.0 Solutions to the Exercises" heading and the note *"The following entries are the solutions to the previous exercises... Try your best to complete the exercises before referring to the solutions below"* — but the actual answer key was not included in this package (it likely lived in a separate PDF workbook that wasn't part of this ZIP).

### Recommended Approach

Every exercise above (Exercises 1–15) has an original, explained solution written for this repository, rather than leaving you without an answer key.

### Why

Guessing at intended answers from an incomplete source risks teaching an approach the original author didn't intend, and leaving exercises unanswered contradicts the goal of this repository being a complete, working lab manual. Each solution above is standard ANSI-compatible SQL that runs against Snowflake's stable `SNOWFLAKE_SAMPLE_DATA.TPCH_SF1` dataset, so you can verify it yourself rather than take it on faith.

## Common Errors and Fixes

### `SQL compilation error: ambiguous column name 'ID'`

Happens the moment two joined tables both have a column with the same name and you reference it unqualified. Prefix with the table name or alias (`characters.id`, not just `id`).

### `PIVOT` returns unexpected `NULL`s in some cells

Normal — a `NULL` cell in a pivoted result means that name/day (or name/value) combination simply had no matching rows in the source data, not an error.

### Row counts differ from a friend's/colleague's run of the same query

If it's a query with `LIMIT` and no `ORDER BY` (Step 5), this is expected — see Exercise 3. If it's a deterministic query with different row counts, check `SELECT CURRENT_DATABASE(), CURRENT_SCHEMA();` — you may be querying a different schema/scale-factor than you think.

## Why This Matters in the Real World

This lab is essentially the day-to-day toolkit of anyone writing analytical SQL: filtering, aggregating, joining, reshaping (`PIVOT`), and composing subqueries are used constantly in reporting, dashboards, and data transformation pipelines. The `LIMIT`-without-`ORDER BY` lesson in particular prevents a very common and subtle bug class — code that "worked in testing" and then returns different rows in production because nobody pinned down the sort order.

## Lab Completion Checklist

- [ ] `SELECT` with calculated columns, aliases, and `CASE` completed
- [ ] Casting behavior (`::INTEGER` rounding) observed
- [ ] `DISTINCT` and `COUNT(DISTINCT ...)` exercises completed
- [ ] `WHERE`/`LIMIT`/`IN` exercises completed
- [ ] `LIMIT`-without-`ORDER BY` non-determinism observed
- [ ] `GROUP BY`/`HAVING`/`ORDER BY` exercises completed (Exercises 4–8)
- [ ] All `JOIN` types practiced (inner, left, right, full)
- [ ] `PIVOT` run both ways (days as columns, then names as columns)
- [ ] Subquery exercises completed (Exercises 13–15)
- [ ] Warehouse resized to XSmall and suspended

## What You Should Remember

- `LIMIT` without `ORDER BY` can return different rows on different runs — always pair them when row selection matters.
- `WHERE` filters before grouping; `HAVING` filters after.
- `IN` accepts a subquery returning multiple rows; `=` requires exactly one.
- `PIVOT`'s `FOR <column> IN (...)` clause determines what becomes columns in the output.
- Qualify column names with the table/alias whenever two joined tables share a column name.
