# Lab 05 — Explore Snowflake Caching

## What This Lab Teaches

Snowflake has three distinct caching layers, and this lab makes you feel the performance difference between them directly by deliberately clearing and reusing each one. You'll also see how the query result cache behaves across roles and sessions — a subtlety that surprises a lot of newcomers.

> By the end of this lab, you should be able to name and distinguish Snowflake's three caches, predict when a given query will or won't hit each one, and explain why the same SQL text run by two different users may or may not reuse a cached result.

## Concepts Before You Start

Snowflake has three separate caches, and they answer different questions:

```text
1. METADATA CACHE          Lives in the cloud services layer.
   (cloud services layer)  Tracks row counts, min/max, etc. per table.
                            Can answer some queries with ZERO warehouse.

2. WAREHOUSE / DATA CACHE  Lives on the local SSD of a running warehouse.
   (local disk cache)      Holds raw table data recently read by that
                            warehouse. Cleared when the warehouse suspends.

3. QUERY RESULT CACHE      Lives in the cloud services layer.
   (result cache)          Stores the full result of a previous query.
                            Reused when the SQL text is byte-identical,
                            the underlying data hasn't changed, and the
                            requesting role has the same access — with
                            NO warehouse required at all.
```

The important relationships: the metadata cache and result cache live above any individual warehouse, so they survive a warehouse being suspended or dropped. The data cache is *tied to a specific running warehouse* — suspending that warehouse discards it, and a differently-sized or newly-resumed warehouse starts with an empty data cache.

`ALTER SESSION SET USE_CACHED_RESULT = FALSE` disables **only the query result cache** for your session. It does **not** disable the metadata cache or the warehouse data cache — you'll prove this directly in this lab.

## Objects Used in This Lab

```text
Role:      TRAINING_ROLE for most of the lab, then SYSADMIN specifically
           to demonstrate cross-role result-cache behavior
Warehouse: JAGUAR_WH
Schema:    SNOWFLAKE_SAMPLE_DATA.TPCH_SF100
```

> **Role note:** this lab is one of the few where the original material *itself* deliberately switches roles mid-lab (from `TRAINING_ROLE` to `SYSADMIN`) to demonstrate that the query result cache is shared across sessions and roles as long as the requesting role has equivalent `SELECT` privileges. Per this repository's rule, replace every `USE ROLE TRAINING_ROLE` with `USE ROLE SYSADMIN` — since both roles collapse to `SYSADMIN` here, you won't be able to reproduce the cross-role comparison literally. The doc below explains the concept fully so you understand what the original exercise was demonstrating even though the two roles are now the same one.

## Step 1 — Set Up and Confirm the Metadata Cache

```sql
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;

USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
USE SCHEMA SNOWFLAKE_SAMPLE_DATA.TPCH_SF100;

ALTER WAREHOUSE JAGUAR_WH SUSPEND;  -- error if already suspended; safe to ignore

SELECT MIN(l_orderkey), MAX(l_orderkey), COUNT(*) FROM lineitem;
```

Open the query's profile (click **Query ID** in the results, then the query, then **Profile**). **Expected:** 100% METADATA-BASED RESULT — the same behavior you saw in Lab 02, now on a much larger table (`TPCH_SF100`), which makes the point that metadata resolution doesn't depend on table size.

## Step 2 — Data Caching in the Compute Cluster

```sql
ALTER SESSION SET USE_CACHED_RESULT = FALSE;

SELECT l_returnflag, l_linestatus,
    SUM(l_quantity) AS sum_qty,
    SUM(l_extendedprice) AS sum_base_price,
    SUM(l_extendedprice * (l_discount)) AS sum_disc_price,
    SUM(l_extendedprice * (l_discount) * (1 + l_tax)) AS sum_charge,
    AVG(l_quantity) AS avg_qty,
    AVG(l_extendedprice) AS avg_price,
    AVG(l_discount) AS avg_disc,
    COUNT(*) AS count_order
FROM lineitem
WHERE l_shipdate <= DATEADD(day, 90, TO_DATE('1998-12-01'))
GROUP BY l_returnflag, l_linestatus
ORDER BY l_returnflag, l_linestatus;
```

This is TPC-H benchmark Query 1. Check the profile's **Percentage Scanned from Cache** metric. **Expected:** on this first run, it will be low or zero — the warehouse was just resumed, so its data cache is cold and everything is read from remote storage.

Now run a variant with a tighter `WHERE` clause covering an overlapping range of the same table:

```sql
SELECT l_returnflag, l_linestatus,
    SUM(l_quantity) AS sum_qty,
    SUM(l_extendedprice) AS sum_base_price,
    SUM(l_extendedprice * (l_discount)) AS sum_disc_price,
    SUM(l_extendedprice * (l_discount) * (1 + l_tax)) AS sum_charge,
    AVG(l_quantity) AS avg_qty,
    AVG(l_extendedprice) AS avg_price,
    AVG(l_discount) AS avg_disc,
    COUNT(*) AS count_order
FROM lineitem
WHERE l_shipdate <= DATEADD(day, 90, TO_DATE('1998-12-01'))
AND l_extendedprice <= 20000
GROUP BY l_returnflag, l_linestatus
ORDER BY l_returnflag, l_linestatus;
```

**Expected:** the cache-scanned percentage should rise, because this query reads largely the same micro-partitions the previous one already pulled into the warehouse's local disk cache.

Then run a query that joins in two more tables:

```sql
SELECT l_orderkey,
    SUM(l_extendedprice * (l_discount)) AS revenue,
    o_orderdate, o_shippriority
FROM customer, orders, lineitem
WHERE c_mktsegment = 'BUILDING'
    AND c_custkey = o_custkey
    AND l_orderkey = o_orderkey
    AND o_orderdate < TO_DATE('1995-03-15')
    AND l_shipdate > TO_DATE('1995-03-15')
GROUP BY l_orderkey, o_orderdate, o_shippriority
ORDER BY 2 DESC, o_orderdate
LIMIT 10;
```

**Expected:** some cache reuse, but less than the previous step — joining in `customer` and `orders` means a meaningful share of the data this query needs was never read before, so it has to come from remote storage.

## Step 3 — Explore Query Result Caching

```sql
ALTER WAREHOUSE JAGUAR_WH SUSPEND;   -- clears the data cache
ALTER SESSION SET USE_CACHED_RESULT = TRUE;

USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
USE SCHEMA SNOWFLAKE_SAMPLE_DATA.TPCH_SF100;

SELECT l_returnflag, l_linestatus,
    SUM(l_quantity) AS JAGUAR_sum_qty,
    SUM(l_extendedprice) AS sum_base_price,
    SUM(l_extendedprice * (l_discount)) AS sum_disc_price,
    SUM(l_extendedprice * (l_discount) * (1 + l_tax)) AS sum_charge,
    AVG(l_quantity) AS avg_qty,
    AVG(l_extendedprice) AS avg_price,
    AVG(l_discount) AS avg_disc,
    COUNT(*) AS count_order
FROM lineitem
WHERE l_shipdate <= DATEADD(day, 90, TO_DATE('1998-12-01'))
GROUP BY l_returnflag, l_linestatus
ORDER BY l_returnflag, l_linestatus;
```

Check the profile — note the caching metric, then suspend the warehouse again and re-run the **exact same query**:

```sql
ALTER WAREHOUSE JAGUAR_WH SUSPEND;

-- Re-run the identical SELECT above.
```

**Expected:** the query completes almost instantly with **no warehouse resumed at all** — Snowsight will show the warehouse still suspended in **Admin → Warehouses**, because the result came entirely from the query result cache, which lives above any individual warehouse.

## Concept: Result Cache Reuse Across Roles and Sessions

The original lab has you grant your training role's warehouse to `SYSADMIN`, switch to `SYSADMIN`, and re-run the identical query to observe that the result cache is still used — proving that cache reuse depends on the *privileges* the requesting role has on the underlying tables, not on which specific role originally ran the query. It then has you open a brand-new worksheet (a new session) under the same role and re-run the query again, showing the result cache also survives across sessions, as long as the SQL text is identical and the role matches.

Because this repository maps `TRAINING_ROLE` and the target role both to `SYSADMIN`, the "switch role" portion of the demonstration collapses to a no-op. What still holds, and what you should verify yourself:

```sql
-- In a brand new worksheet (a new session), same role:
USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
USE SCHEMA SNOWFLAKE_SAMPLE_DATA.TPCH_SF100;

-- Re-run the identical query from Step 3 above.
```

**Expected:** cache reuse across the new session, since the role and SQL text both match. In a real multi-role environment, the general rule is: the query result cache is a property of the *query text + the data's state*, gated by whether your current role has equivalent read access — not tied to one specific role or one specific worksheet.

## Step 4 — Break the Result Cache Deliberately

```sql
SELECT l_returnflag, l_linestatus,
    SUM(l_quantity) AS JAGUAR_sum_qty_new,
    SUM(l_extendedprice) AS sum_base_price,
    SUM(l_extendedprice * (l_discount)) AS sum_disc_price,
    SUM(l_extendedprice * (l_discount) * (1 + l_tax)) AS sum_charge,
    AVG(l_quantity) AS avg_qty,
    AVG(l_extendedprice) AS avg_price,
    AVG(l_discount) AS avg_disc,
    COUNT(*) AS count_order
FROM lineitem
WHERE l_shipdate <= DATEADD(day, 90, TO_DATE('1998-12-01'))
GROUP BY l_returnflag, l_linestatus
ORDER BY l_returnflag, l_linestatus;
```

Only the column alias changed (`JAGUAR_sum_qty` → `JAGUAR_sum_qty_new`). **Expected:** the result cache is *not* reused — the SQL text isn't byte-identical to the earlier query, even though it computes the same values. Check the profile: you should see most of the result still came from the warehouse **data** cache (since that warehouse was recently active and the underlying rows are the same), just not the **result** cache.

## Step 5 — Cleanup

```sql
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

## Common Errors and Fixes

### `Warehouse JAGUAR_WH cannot be suspended`

Expected any time you suspend an already-suspended warehouse in this lab — the lab intentionally suspends multiple times in a row to force cache clears. Not an error to fix, just acknowledge and continue.

### Cache percentage doesn't match what the doc predicts

Cache behavior is a *best effort* optimization, not a guarantee — background maintenance, other queries sharing the warehouse, or Snowflake's internal cache eviction can all shift the exact percentage. Focus on the *direction* of the trend (higher vs. lower) rather than expecting an exact number every time.

### `SQL compilation error: Unsupported subquery type cannot be evaluated` (from copy/pasting inconsistent alias case)

If you're comparing a "changed alias" query to the original, double-check the entire statement is otherwise character-for-character identical — even whitespace and casing differences in comments outside the actual clause change the cache key.

## Why This Matters in the Real World

Cache-aware query design directly affects both cost and latency. A dashboard that runs the same query verbatim on every page load can be essentially free after the first execution, thanks to the result cache. Conversely, teams that unintentionally parameterize timestamps into every query (e.g., embedding `CURRENT_TIMESTAMP()` results as literals) defeat result caching without realizing it. Understanding which cache you're relying on also explains a lot of "why did this get slow again" moments — usually a warehouse got suspended and its data cache reset.

## Lab Completion Checklist

- [ ] Observed a metadata-only cache hit (no warehouse needed)
- [ ] Observed a cold data-cache run, then a warmer one with overlapping data
- [ ] Observed a join reducing cache-hit percentage
- [ ] Observed the query result cache answering a query with the warehouse suspended
- [ ] Observed a changed alias defeating the result cache while still hitting the data cache
- [ ] Warehouse resized to XSmall and suspended

## What You Should Remember

- Three caches: metadata (cloud services, no warehouse needed), data (per-warehouse local disk, cleared on suspend), result (cloud services, requires identical SQL text and equivalent role privileges).
- `USE_CACHED_RESULT = FALSE` disables only the result cache.
- Suspending a warehouse clears its data cache but never touches the metadata or result caches.
- Even a one-character change to query text (like an alias) defeats the result cache.
- Result cache reuse depends on privilege equivalence, not on being the exact same role or session that first ran the query.
