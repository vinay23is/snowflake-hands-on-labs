# Lab 17 — Determine Appropriate Warehouse Sizes

## What This Lab Teaches

You'll run the identical, deliberately memory-hungry query on progressively larger warehouses (X-Small through X-Large) and watch spilling-to-disk metrics disappear as size increases — the concrete, measurable version of "how do I know what size warehouse I need?"

> By the end of this lab, you should be able to read a query profile's spilling metrics, understand the difference between scaling up (bigger warehouse) and scaling out (more clusters), and use `QUERY_HISTORY` to compare execution time across warehouse sizes for the same query.

## Concepts Before You Start

**Warehouse sizes and scaling up.** Snowflake warehouse sizes step through roughly doubling compute at each tier:

```text
X-Small -> Small -> Medium -> Large -> X-Large -> 2X-Large -> 3X-Large -> 4X-Large -> ...
```

(Some accounts/regions also offer 5X-Large and 6X-Large.) Moving up this scale is **scaling up**: each size roughly doubles the compute (and credit cost per hour) of the one before it, which speeds up a single query by giving it more memory and parallelism to work with — this is what this lab exercises directly.

**Scaling out (multi-cluster warehouses).** A separate axis entirely: a multi-cluster warehouse (`MAX_CLUSTER_COUNT > 1`, which you configured on `JAGUAR_WH2` back in [Lab 02](02-lab-02-storage-and-compute.md)) adds *additional same-sized clusters* to handle more **concurrent queries**, not to make any single query faster.

```text
Scaling UP (bigger warehouse):        Scaling OUT (multi-cluster):
  X-Small -> Small -> Medium             Cluster 1
  (speeds up ONE query)                  Cluster 2      (handles MORE
                                          Cluster 3       concurrent queries)
```

If a single query is slow, scale up. If many queries queue up waiting for a warehouse during busy periods, scale out. They solve different problems, and picking the wrong one wastes money without fixing the actual bottleneck.

**Spilling to storage.** When a warehouse doesn't have enough memory to complete an operation (commonly a large sort, join, or window function), it spills intermediate results first to local disk, then — if local disk also fills up — to remote cloud storage. Both are dramatically slower than in-memory processing, and remote spilling is the more severe of the two. A profile showing heavy spilling is the clearest possible signal that a warehouse is undersized for that specific query.

## Objects Used in This Lab

```text
Role:      SYSADMIN
Warehouse: JAGUAR_WH
Schema:    SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL
```

## Cost Warning

This lab intentionally runs the same query on `Medium`, `Large`, and `X-Large` warehouses. Each size roughly doubles the credit-per-hour cost of the previous one, and `X-Large` in particular can consume credits quickly even for a short-running query, since Snowflake bills a minimum of 60 seconds per resume regardless of how briefly the query actually runs. Suspend the warehouse immediately after each test as instructed, and treat the `X-Large` step as optional if you're watching trial credits closely — the lesson (spilling disappears as size increases, up to a point) is already visible by the `Large` step.

## Step 1 — Baseline on X-Small

```sql
USE ROLE TRAINING_ROLE;  -- see note below
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
USE SNOWFLAKE_SAMPLE_DATA.TPCDS_SF10TCL;

ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH RESUME;
ALTER SESSION SET USE_CACHED_RESULT = FALSE;
ALTER SESSION SET QUERY_TAG = 'JAGUAR_WH_Sizing';
```

> Per this repository's standing rule, use `USE ROLE SYSADMIN;` instead of `USE ROLE TRAINING_ROLE;` here and throughout this lab.

`QUERY_TAG` labels every query run in this session with a searchable string — you'll use it in Step 6 to pull back exactly the queries from this lab's benchmark, filtering out everything else in your account's query history.

```sql
SELECT cs_bill_customer_sk, cs_order_number, i_product_name, cs_sales_price,
    SUM(cs_sales_price) OVER (
        PARTITION BY cs_order_number
        ORDER BY i_product_name
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS run_sum
FROM catalog_sales, date_dim, item
WHERE cs_sold_date_sk = d_date_sk
AND cs_item_sk = i_item_sk
AND d_year IN (2000) AND d_moy IN (1,2,3,4,5,6)
LIMIT 100;
```

This query computes a running total (`ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`) partitioned per order, over a 6-month slice of a multi-billion-row `TPCDS_SF10TCL.catalog_sales` table — genuinely memory-intensive on a small warehouse.

Open the Query Profile, click the `WindowFunction[1]` operator, and note its performance metrics. **Expected result on X-Small:** significant spilling to local storage, and likely some spilling to remote storage too.

## Step 2 — Medium

```sql
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = Medium;
ALTER WAREHOUSE JAGUAR_WH RESUME;
```

Re-run the identical query from Step 1, open its profile, click `WindowFunction[1]` again. **Expected result:** noticeably less spilling to local/remote storage than X-Small, and faster overall execution.

## Step 3 — Large

```sql
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = Large;
ALTER WAREHOUSE JAGUAR_WH RESUME;
```

Re-run the same query again. **Expected result:** no spilling to local or remote storage at all — the warehouse now has enough memory to hold the entire window-function operation without touching disk.

## Step 4 — X-Large (Optional, Cost-Conscious)

```sql
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XLarge;
ALTER WAREHOUSE JAGUAR_WH RESUME;
```

Re-run the query once more and note the performance. **Expected result:** likely similar or only marginally faster than Large for this particular query — once spilling has already been eliminated at Large, additional size mostly buys extra parallelism/throughput rather than fixing anything broken. This is the practical lesson: **more size isn't free, and past the point where spilling disappears, the returns diminish** — the goal is finding the smallest warehouse that eliminates spilling, not the largest warehouse available.

```sql
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
```

## Step 5 — Compare via INFORMATION_SCHEMA

```sql
SELECT query_id, query_text, warehouse_size, (execution_time / 1000) AS Time_in_seconds
FROM TABLE(INFORMATION_SCHEMA.QUERY_HISTORY_BY_SESSION())
WHERE query_tag = 'JAGUAR_WH_Sizing'
AND WAREHOUSE_SIZE IS NOT NULL
AND QUERY_TYPE LIKE 'SELECT'
ORDER BY start_time DESC;
```

This pulls every tagged query from Step 1–4 back with its warehouse size and execution time side by side, using the low-latency `INFORMATION_SCHEMA` path.

## Step 6 — Compare via ACCOUNT_USAGE (More Detail, More Latency)

```sql
SELECT query_id, query_text, warehouse_size, (execution_time / 1000) AS Time_in_seconds,
    partitions_total, partitions_scanned,
    bytes_spilled_to_local_storage, bytes_spilled_to_remote_storage, query_load_percent
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE query_tag = 'JAGUAR_WH_Sizing'
AND WAREHOUSE_SIZE IS NOT NULL
AND QUERY_TYPE LIKE 'SELECT'
ORDER BY start_time DESC;
```

`ACCOUNT_USAGE.QUERY_HISTORY` exposes the actual spilling byte counts directly in SQL (rather than requiring you to click through each query's profile), at the cost of the up-to-45-minute-plus latency `ACCOUNT_USAGE` views carry — if you run this immediately after the lab, your most recent queries may not have landed in this view yet.

## Step 7 — Cleanup

```sql
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

## Common Errors and Fixes

### `ACCOUNT_USAGE.QUERY_HISTORY` query returns no rows immediately after the lab

Expected — see the latency note in Step 6. Re-run the `INFORMATION_SCHEMA` version from Step 5 instead for immediate results, and revisit the `ACCOUNT_USAGE` version an hour or so later if you want the spilling byte counts specifically.

### X-Large query doesn't seem faster, or seems slower, than Large

Not necessarily a problem — see Step 4's explanation. Once spilling is already eliminated, additional warehouse size mostly helps with parallelism across large scans, not this particular window-function bottleneck; some queries genuinely plateau. This is a legitimate finding, not something to debug further.

### Costs concern you before finishing every size tier

Stop after the `Large` step — the core lesson (spilling disappears as size increases) is already fully demonstrated by X-Small → Medium → Large. The `X-Large` step is explicitly marked optional in this repository for exactly this reason.

## Why This Matters in the Real World

Right-sizing warehouses against real spilling metrics — rather than guessing, or defaulting to "just use a bigger warehouse whenever something feels slow" — is one of the highest-leverage cost/performance decisions a Snowflake team makes. A warehouse permanently oversized for its typical workload burns credits every hour it's running; a warehouse undersized for an important recurring query burns time (and often ends up costing more anyway once spilling inflates execution time on that permanently-smaller warehouse). Query tagging, as used here, is exactly how teams isolate specific workloads for this kind of analysis in a shared account with lots of unrelated query traffic.

## Lab Completion Checklist

- [ ] Baseline query run on X-Small with spilling observed
- [ ] Same query re-run on Medium and Large, spilling reduction observed
- [ ] (Optional) Same query run on X-Large and diminishing returns observed
- [ ] Results compared via `INFORMATION_SCHEMA.QUERY_HISTORY_BY_SESSION`
- [ ] Results compared via `ACCOUNT_USAGE.QUERY_HISTORY` (including spilled-bytes columns)
- [ ] Warehouse resized to XSmall and suspended

## What You Should Remember

- Scaling up (bigger warehouse) speeds up a single query; scaling out (more clusters) handles more concurrent queries — they solve different problems.
- Spilling to local, and especially remote, storage in a query profile is the clearest sign a warehouse is undersized for that query.
- The right warehouse size is the smallest one that eliminates spilling for your workload — not the largest one available.
- `QUERY_TAG` lets you isolate a specific workload's queries in `QUERY_HISTORY` views, separate from all other account activity.
- `INFORMATION_SCHEMA` gives low-latency query history; `ACCOUNT_USAGE` gives more detail (like exact spilled bytes) at higher latency.
