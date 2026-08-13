# Lab 13 — Use High-Performing Functions

## What This Lab Teaches

Snowflake ships **approximation functions** that trade a small, statistically-bounded amount of accuracy for dramatically better performance on very large datasets. This lab has you compare an exact calculation against its approximate counterpart on real multi-hundred-million-row tables and observe both the speed difference and how close the approximate answer actually is.

> By the end of this lab, you should be able to explain what `HLL()` and `APPROX_PERCENTILE()` trade off against their exact equivalents, and know when reaching for an approximation function is the right call.

## Concepts Before You Start

**HyperLogLog (`HLL`).** Counting *exact* distinct values (`COUNT(DISTINCT col)`) requires tracking every unique value seen, which gets expensive in memory and compute as cardinality grows. HyperLogLog is a probabilistic algorithm that estimates distinct count using a small, fixed amount of memory regardless of how many rows are scanned, at the cost of a small, bounded error (typically under 2%).

**Approximate percentiles (`APPROX_PERCENTILE`).** Computing an exact median or percentile requires sorting (or an equivalent full ordering) of the entire dataset. `APPROX_PERCENTILE` uses a sketch-based algorithm (t-digest) to estimate a percentile without a full sort, again trading a small amount of precision for a large performance gain on big tables.

**When to use which.** Exact functions (`COUNT(DISTINCT ...)`, `MEDIAN`) are appropriate for smaller datasets or when you need a guaranteed-exact number (e.g., financial reporting). Approximate functions are appropriate for dashboards, exploratory analysis, and any case where "about 41.2 million distinct customers" is just as useful as "exactly 41,204,318."

## Objects Used in This Lab

```text
Role:      SYSADMIN
Warehouse: JAGUAR_WH
Schema:    SNOWFLAKE_SAMPLE_DATA.TPCH_SF100, SNOWFLAKE_SAMPLE_DATA.TPCH_SF1000
```

## Cost and Time Warning

This lab deliberately queries `TPCH_SF100` (≈600 million `lineitem` rows) and `TPCH_SF1000` (≈6 **billion** `lineitem` rows) with `Medium`-sized warehouses. These queries will consume noticeably more credits and take longer than anything in earlier labs. If you're cost-conscious on a trial account, it's reasonable to run the `SF100`-scale comparisons only and read the `SF1000`/`MEDIAN` step rather than execute it — the lesson (approximate functions are faster, with acceptably close results) holds at either scale.

## Step 1 — Approximate Count with HyperLogLog

```sql
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;

USE ROLE SYSADMIN;
ALTER SESSION SET USE_CACHED_RESULT = FALSE;

USE WAREHOUSE JAGUAR_WH;
USE DATABASE SNOWFLAKE_SAMPLE_DATA;
USE SCHEMA TPCH_SF100;

ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = 'XSmall';
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH RESUME;

SELECT HLL(l_orderkey) FROM lineitem;
```

```sql
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH RESUME;

SELECT COUNT(DISTINCT l_orderkey) FROM lineitem;
```

**Expected result:** both queries return a similar number (`HLL`'s estimate should be within a percent or two of the exact `COUNT(DISTINCT ...)`), but `HLL` should complete noticeably faster — the gap widens as table size grows, which is the entire point of the comparison. Suspending and resuming the warehouse between the two queries clears the data cache so neither one gets an unfair speed advantage from cached blocks the other already warmed up.

## Step 2 — Approximate Percentile Estimation

```sql
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = 'Medium';
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH RESUME;

USE SCHEMA SNOWFLAKE_SAMPLE_DATA.TPCH_SF1000;

SELECT MEDIAN(l_extendedprice) FROM LINEITEM;
```

`LINEITEM` at `TPCH_SF1000` has roughly 6 billion rows — expect this exact `MEDIAN` calculation to take a meaningfully long time even on a `Medium` warehouse.

```sql
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH RESUME;

SELECT APPROX_PERCENTILE(l_extendedprice, 0.5) FROM LINEITEM;
```

**Expected result:** `APPROX_PERCENTILE(l_extendedprice, 0.5)` (the 50th percentile, i.e., the approximate median) should complete substantially faster than the exact `MEDIAN` call, while returning a value very close to it — Snowflake's own documentation and this comparison are both making the same point: for a value like "typical order line price," the approximate answer is close enough for almost any analytical purpose, at a fraction of the cost.

## Step 3 — Cleanup

```sql
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

## Common Errors and Fixes

### Queries against `TPCH_SF1000` take an unexpectedly long time or seem to hang

This is expected at billion-row scale, especially for the exact `MEDIAN` calculation on a `Medium` warehouse — it's not stuck, just genuinely working through a lot of data. If it's taking longer than you're willing to wait, cancel it (the stop/cancel icon next to a running query in Snowsight) and treat the doc's explanation as sufficient, or scale up temporarily (`ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = 'Large';`) — remember to scale back down afterward per [Lab 17](17-lab-17-warehouse-sizing.md)'s cost guidance.

### `HLL` and `COUNT(DISTINCT ...)` return very different numbers (more than a few percent apart)

Unexpected for this dataset — double check both queries ran against the exact same table/schema and that the data cache wasn't stale from a previous different query. HyperLogLog's typical error bound is small (roughly 1.6% standard error), so a large discrepancy suggests you compared against different underlying data, not a flaw in the function.

## Why This Matters in the Real World

Approximation functions are a standard tool for cost control on genuinely large tables — a dashboard showing "approximately 2.3M unique visitors this month" computed with `HLL` can be dramatically cheaper to refresh than an exact `COUNT(DISTINCT)`, especially if it refreshes frequently. Knowing which of your organization's metrics actually need exactness (financial totals, contractual reporting) versus which can tolerate a small approximation error (dashboard KPIs, exploratory analysis) is a real cost-engineering skill, not just a Snowflake trivia fact.

## Lab Completion Checklist

- [ ] `HLL()` and `COUNT(DISTINCT ...)` compared on `TPCH_SF100.lineitem`
- [ ] Warehouse cache cleared between comparison queries via suspend/resume
- [ ] `MEDIAN()` and `APPROX_PERCENTILE()` compared (fully or read-through, depending on cost tolerance)
- [ ] Performance and accuracy differences observed and understood
- [ ] Warehouse resized to XSmall and suspended

## What You Should Remember

- `HLL()` approximates distinct counts with small, bounded error and much better performance than `COUNT(DISTINCT ...)` at scale.
- `APPROX_PERCENTILE()` approximates percentiles (including median) far faster than an exact `MEDIAN()` on large tables.
- Suspending and resuming a warehouse between benchmark queries clears the data cache so comparisons are fair.
- Approximate functions are the right default for dashboards and exploratory work; exact functions remain appropriate when correctness is contractually or financially required.
