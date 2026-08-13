# Troubleshooting

A consolidated reference for errors you're likely to hit across these labs. Each lab doc also has a lab-specific **Common Errors and Fixes** section for issues unique to that lab's material — check there first if the error happened during a specific lab, and use this page for general, cross-cutting issues.

## Object does not exist / not authorized

```text
SQL compilation error: Object 'X' does not exist, or operation cannot be performed.
```

The single most common cause is a context mismatch — you're pointed at the wrong database/schema, or the wrong role for the object you're trying to reach. Check:

```sql
SELECT CURRENT_ROLE(), CURRENT_WAREHOUSE(), CURRENT_DATABASE(), CURRENT_SCHEMA();
```

If the context looks right, the second most common cause is a genuine privilege gap — the object exists, but your current role hasn't been granted access to it (or to a container above it; see [Lab 14](14-lab-14-access-control.md)'s explanation of the layered `USAGE` requirement). Check:

```sql
SHOW GRANTS TO ROLE <current_role>;
```

## Warehouse does not exist

```sql
SHOW WAREHOUSES;
```

If the warehouse you expect isn't listed, either it was never created under this role, or it was dropped. Roles only see warehouses they've been granted `USAGE` on (directly, or via role inheritance) — if you're certain the warehouse exists, check which role owns it and whether your current role has been granted access.

## Insufficient privileges

```text
SQL access control error: Insufficient privileges to operate on <object type> 'X'
```

This repository defaults to `SYSADMIN` throughout, per the source material's instruction to substitute it for `TRAINING_ROLE`. A handful of operations genuinely require a different role, and using `SYSADMIN` for them will always produce this error, no matter how the rest of your context is set:

| Operation | Required role | Why |
| --- | --- | --- |
| `ALTER USER` (changing another user's or your own login defaults) | `SECURITYADMIN` | User/login management is scoped to `SECURITYADMIN`, not `SYSADMIN`. |
| `CREATE ROLE` / `DROP ROLE` / `GRANT ROLE ... TO USER` | `SECURITYADMIN` | Role lifecycle and role-to-user grants are `SECURITYADMIN` territory. |
| Querying `SNOWFLAKE.ACCOUNT_USAGE` views, or granting that access to another role | `ACCOUNTADMIN` (until access is extended) | Account-wide usage/billing data is restricted by default; see [Lab 18](18-lab-18-billing-and-usage.md)'s Environment Note for the one-time `GRANT IMPORTED PRIVILEGES` fix. |

If you hit this error somewhere not listed above, it's most likely because the role creating an object doesn't automatically have every privilege on that object — e.g., `SYSADMIN` creating a warehouse doesn't automatically grant `USAGE` on it to other roles; that's a separate `GRANT` step (see [Lab 14](14-lab-14-access-control.md)).

## Query produced no results

An empty result set is not the same thing as an error, and Snowflake won't warn you about it — a `SELECT` can legitimately return zero rows. Common legitimate reasons across these labs: a table was just created and never populated (Lab 01/02), a `WHERE` clause filtered out every row (check your filter logic against the actual data), or you're looking at a freshly truncated/emptied table (Lab 09). Before assuming something is broken, run an unfiltered `SELECT COUNT(*) FROM <table>;` to confirm whether the table has any data at all.

## Warehouse already suspended

```text
Invalid state. Warehouse X cannot be suspended.
```

This means exactly what it says: the warehouse was already stopped when you tried to suspend it again. Several labs in this repository suspend a warehouse multiple times in a row deliberately (to force cache clears), so this message is often expected, not a bug — see [Lab 02](02-lab-02-storage-and-compute.md) and [Lab 05](05-lab-05-caching.md) specifically. It's safe to ignore and continue to the next statement.

## SQL compilation error: syntax error

Beyond ordinary typos, two specific patterns account for most of these across these labs:

- **Hyphenated JSON keys in colon notation** (e.g., `v:data.air.dew-point`) parse as subtraction unless quoted: `v:data.air."dew-point"`. See [Lab 15](15-lab-15-semi-structured-json.md).
- **Reserved/ambiguous unquoted identifiers.** Column names that collide with SQL keywords, or unquoted references to `SHOW`-command output columns that are lowercase (like `"name"` from `SHOW TABLES`), need double-quoting to match exactly. See [Lab 11](11-lab-11-functions.md).

## Deprecated function names

Snowflake occasionally renames functions as part of ongoing product changes. This repository already substitutes the one deprecated function the source material used (`SYSTEM$WHITELIST` → `SYSTEM$ALLOWLIST`, see [Lab 11](11-lab-11-functions.md)'s Lab Correction). If you hit an "unknown function" error on something not covered here, search [Snowflake's SQL function reference](https://docs.snowflake.com/en/sql-reference-functions) for the current name — Snowflake's documentation generally keeps a note on any renamed or deprecated function pointing to its replacement.

## Materialized view / feature not supported on this edition

```text
Unsupported feature 'MATERIALIZED VIEWS'
```

Some features used in this training material — materialized views specifically ([Lab 06](06-lab-06-database-objects.md)) — require Snowflake Enterprise Edition or higher. This is an account-edition limitation, not a SQL error you can work around; either upgrade your trial's edition (often available from account settings) or treat the affected step as read-only material rather than something to execute yourself.

## Time Travel data not available

```text
Time travel data is not available for table 'X'. The requested time is either beyond the allowed time travel period or before the object creation time.
```

Check your table's/account's retention setting:

```sql
SHOW PARAMETERS LIKE 'DATA_RETENTION_TIME_IN_DAYS';
```

Standard Edition defaults to 1 day. If the timestamp or statement ID you're referencing falls outside that window, Time Travel cannot recover it — this is a hard boundary, not a configuration mistake in your query. See [Lab 16](16-lab-16-continuous-data-protection.md).

## UNDROP fails with "already exists"

`UNDROP` cannot restore an object into a name that's currently occupied by an active object. Rename the currently-active object out of the way first, then retry `UNDROP` — see [Lab 16](16-lab-16-continuous-data-protection.md)'s object-naming section for a full walkthrough.

## Costs higher than expected

If your trial credits are depleting faster than expected, check for warehouses left running:

```sql
SHOW WAREHOUSES;
```

Look at the `state` column — anything `STARTED` that you're not actively using should be suspended. Also check for tasks left resumed (Lab 10 specifically warns about this):

```sql
SHOW TASKS;
```

Suspend any task in a `started` state that you don't intend to keep running, and confirm with `SHOW TASKS;` again afterward.
