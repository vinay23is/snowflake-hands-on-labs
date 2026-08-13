# Lab 08 — Review the Query Profile

## What This Lab Teaches

How to read `EXPLAIN` plans and the Query Profile — Snowsight's visual breakdown of how a query actually executed, including which operators ran, how long each took, and how much data moved between them.

> By the end of this lab, you should be able to run an `EXPLAIN` plan before executing a query, navigate to a completed query's profile from both the worksheet and the History page, and compare how a `LIMIT` clause changes a plan's shape.

## Concepts Before You Start

**`EXPLAIN` vs. Query Profile.** `EXPLAIN` shows Snowflake's *planned* execution strategy without actually running the query — useful for a quick sanity check on an expensive query before committing compute to it. The Query Profile, by contrast, is generated *after* a query actually runs, and shows real execution statistics: actual rows processed per operator, actual time spent, actual bytes spilled to disk, etc. `EXPLAIN` is a prediction; the Query Profile is a report card.

**Reading a profile.** The profile renders as a tree of operators (table scans, joins, sorts, aggregations...) connected top to bottom. Each operator's box shows the percentage of total query time it consumed — the operator with the highest percentage is usually where your tuning effort should go first.

## Objects Used in This Lab

```text
Role:      SYSADMIN
Warehouse: JAGUAR_WH
Schema:    SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL
```

## Step 1 — Set Up and Run an EXPLAIN Plan

```sql
USE ROLE SYSADMIN;
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
USE SCHEMA SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL;

ALTER SESSION SET USE_CACHED_RESULT = FALSE;

EXPLAIN
SELECT c_customer_sk,
    c_customer_id,
    c_last_name,
    (ca_street_number || ' ' || ca_street_name),
    ca_city, ca_state
FROM customer, customer_address
WHERE c_customer_id = ca_address_id
AND c_customer_sk BETWEEN 100000 AND 600000
ORDER BY ca_city, ca_state
LIMIT 10;
```

`EXPLAIN` returns a plan, not query results — no rows of customer data come back, just the operator tree Snowflake intends to use. Review it: you should see a join between `customer` and `customer_address`, a filter on the `c_customer_sk` range, a sort, and a final row-limiting step.

## Step 2 — Run the Same Query for Real

```sql
SELECT c_customer_sk,
    c_customer_id,
    c_last_name,
    (ca_street_number || ' ' || ca_street_name),
    ca_city, ca_state
FROM customer, customer_address
WHERE c_customer_id = ca_address_id
AND c_customer_sk BETWEEN 100000 AND 600000
ORDER BY ca_city, ca_state
LIMIT 10;
```

## Step 3 — Open the Query Profile

Click **Query ID** in the results pane, then click the ID itself to open the query detail page, then the **Profile** tab. Walk through each operator box and note the time percentage, rows processed, and any warnings (spilling, exploding joins, etc. — none expected for this small `LIMIT 10` query).

## Step 4 — EXPLAIN Without LIMIT

```sql
EXPLAIN
SELECT c_customer_sk,
    c_customer_id,
    c_last_name,
    (ca_street_number || ' ' || ca_street_name),
    ca_city, ca_state
FROM customer, customer_address
WHERE c_customer_id = ca_address_id
AND c_customer_sk BETWEEN 100000 AND 600000
ORDER BY ca_city, ca_state;
```

**Compare to Step 1's plan:** removing `LIMIT` typically removes the early-termination optimization Snowflake could apply when it only needed the first 10 sorted rows — without it, the full filtered/joined result set has to be sorted before any rows can be returned, which is a heavier sort step in the plan.

## Step 5 — Run Without LIMIT or EXPLAIN

```sql
SELECT c_customer_sk,
    c_customer_id,
    c_last_name,
    (ca_street_number || ' ' || ca_street_name),
    ca_city, ca_state
FROM customer, customer_address
WHERE c_customer_id = ca_address_id
AND c_customer_sk BETWEEN 100000 AND 600000
ORDER BY ca_city, ca_state;
```

Open its profile and compare total execution time and the sort operator's cost against Step 3's `LIMIT 10` version — expect this one to take noticeably longer, since it has to sort the entire qualifying result set instead of just enough rows to satisfy a 10-row limit.

## Step 6 — Browse Query History

Navigate to **Activity → Query History** (formerly just **History**). Your two most recent queries should be at the top. Click any other query ID from the list to view its profile — this is the second, equally common way to reach a query's profile (the first being straight from a worksheet's results pane right after running it).

## Step 7 — Cleanup

```sql
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

## Common Errors and Fixes

### `EXPLAIN` output looks unfamiliar / textual instead of a diagram

Some clients render `EXPLAIN` as a text table of operators rather than the graphical tree Snowsight shows for a completed query's profile — both represent the same planned execution, just displayed differently. In Snowsight itself, `EXPLAIN` results render as a table you can also switch to a visual view for.

### Query History doesn't show a query you just ran

History has a short propagation delay in some cases; refresh the page. If you changed roles or context between running the query and checking History, note that History is scoped to what your current role has visibility into — if the query ran under a different role, you may not see it.

### Profile shows heavy "Bytes spilled to local/remote storage"

Not something you should see in this specific lab's `X-Small`-sized queries against a `LIMIT 10` result, but if you do: it means the warehouse ran out of memory for an operation (usually a sort or join) and had to spill intermediate data to disk. [Lab 17](17-lab-17-warehouse-sizing.md) covers this in depth — the usual fix is a larger warehouse.

## Why This Matters in the Real World

Query profiling is the primary tool for diagnosing "why is this query slow" in production — spotting an expensive join, an unnecessary full table scan, or spilling to disk directly from the profile is usually faster than guessing from the SQL text alone. `EXPLAIN` is cheap (no compute cost for the query itself) and worth running on any query you're about to run against a large table for the first time.

## Lab Completion Checklist

- [ ] Ran an `EXPLAIN` plan with `LIMIT`
- [ ] Ran the query for real and reviewed its Query Profile
- [ ] Ran an `EXPLAIN` plan without `LIMIT` and compared plans
- [ ] Ran the unlimited query and compared actual profiles
- [ ] Opened a profile via Query History instead of the worksheet results pane
- [ ] Warehouse resized to XSmall and suspended

## What You Should Remember

- `EXPLAIN` predicts a plan without running the query; the Query Profile reports what actually happened.
- `LIMIT` can let Snowflake skip sorting/processing the full result set — removing it often changes the plan meaningfully.
- Query History is a second path to any past query's profile, independent of which worksheet ran it.
- Spilling to local/remote storage in a profile is a strong signal the warehouse is undersized for that query.
