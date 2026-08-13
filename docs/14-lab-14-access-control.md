# Lab 14 — Access Control and User Management

## What This Lab Teaches

Snowflake's role-based access control (RBAC) model, hands-on: inspecting existing grants, creating custom roles, granting object privileges, and building a parent/child role hierarchy to see how privilege inheritance actually propagates.

> By the end of this lab, you should be able to read `SHOW GRANTS` output, create a role and grant it both to a user and to another role, grant specific object privileges, and explain why a parent role can (or can't) see objects created by a child role depending on how the hierarchy is wired.

## Concepts Before You Start

**The access control chain:**

```text
USER
 |
 v
ROLE          -- a named bundle of privileges; granted to users (and to other roles)
 |
 v
PRIVILEGE     -- a specific permission (USAGE, SELECT, CREATE TABLE, ...)
 |
 v
OBJECT        -- the warehouse/database/schema/table/etc. the privilege applies to
```

Users are never granted privileges directly — privileges are always granted to a *role*, and roles are granted to users (or to other roles). This indirection is what makes RBAC manageable: you can change what a group of people can do by changing one role's grants, instead of hunting down every individual user.

**`GRANT ROLE` vs. `GRANT <privilege> ON <object>`.** These look similar but do very different things. `GRANT ROLE JAGUAR_child TO ROLE JAGUAR_parent` makes `JAGUAR_parent` *inherit* everything `JAGUAR_child` can do — this is about role hierarchy. `GRANT USAGE ON WAREHOUSE JAGUAR_WH TO ROLE JAGUAR_child` gives that specific role a specific privilege on a specific object — this is about object access. `GRANT USAGE` (on a database/schema/warehouse) is what lets a role "see into" a container at all; `GRANT SELECT`/`GRANT CREATE TABLE`/etc. (on the objects within) is what lets it actually do something once inside.

**Role hierarchy and visibility.** A role only sees objects it was directly granted access to, *or* objects visible to any role beneath it in the hierarchy that has been granted **up** to it. Granting `JAGUAR_child TO ROLE JAGUAR_parent` is what makes `JAGUAR_parent` inherit `JAGUAR_child`'s visibility — without that grant, two roles can be completely blind to each other's objects even if one intuitively feels "senior."

## Objects Used in This Lab

```text
Roles:     SECURITYADMIN, SYSADMIN (built-in);
           JAGUAR_CLASSIFIED, JAGUAR_GENERAL, JAGUAR_child, JAGUAR_parent (custom)
Warehouse: JAGUAR_WH, JAGUAR_SHARED_WH
Database:  JAGUAR_DB, JAGUAR_CLASSIFIED_DB
```

## Environment Note — Role Management Requires SECURITYADMIN

This lab is the other main place (besides Lab 01's `ALTER USER`) where staying on `SYSADMIN` genuinely doesn't work. Creating, dropping, and granting *roles themselves* (as opposed to granting privileges on data objects) is `SECURITYADMIN` territory in Snowflake's built-in hierarchy. Every `CREATE ROLE`, `DROP ROLE`, and `GRANT ROLE ... TO USER` below intentionally uses `SECURITYADMIN`; granting privileges *on* objects (warehouses, databases, tables) to those roles is done as `SYSADMIN`, which owns those objects by default.

## Step 1 — Inspect Existing Grants

```sql
CREATE WAREHOUSE IF NOT EXISTS JAGUAR_WH;
CREATE DATABASE IF NOT EXISTS JAGUAR_DB;

SHOW GRANTS TO USER <your_username>;
SHOW GRANTS TO ROLE SYSADMIN;
SHOW GRANTS TO ROLE SECURITYADMIN;
```

`SHOW GRANTS TO USER` lists which roles a user holds; `SHOW GRANTS TO ROLE <role>` lists what privileges that role itself has been granted. Note that in your own account there's no `TRAINING_ROLE` to inspect — the original lab's version of this step compared a classroom-specific role against the built-in ones; here, comparing `SYSADMIN` and `SECURITYADMIN` to each other already illustrates that different built-in roles are scoped to very different responsibilities.

## Step 2 — Create Custom Roles and Grant Them

```sql
USE ROLE SECURITYADMIN;

CREATE ROLE JAGUAR_CLASSIFIED;
CREATE ROLE JAGUAR_GENERAL;

GRANT ROLE JAGUAR_CLASSIFIED, JAGUAR_GENERAL TO ROLE SYSADMIN;
GRANT ROLE JAGUAR_CLASSIFIED, JAGUAR_GENERAL TO USER <your_username>;
```

Granting the new roles *to* `SYSADMIN` means `SYSADMIN` (and anyone who can assume it) can see and manage objects owned by these roles later — a common pattern so administrative roles retain oversight of custom roles created underneath them. Granting them to your own user is what lets you actually switch into (`USE ROLE`) either one.

```sql
USE ROLE SYSADMIN;

CREATE WAREHOUSE JAGUAR_SHARED_WH;

GRANT USAGE ON WAREHOUSE JAGUAR_SHARED_WH TO ROLE JAGUAR_CLASSIFIED;
GRANT USAGE ON WAREHOUSE JAGUAR_SHARED_WH TO ROLE JAGUAR_GENERAL;

CREATE DATABASE JAGUAR_CLASSIFIED_DB;

GRANT USAGE ON DATABASE JAGUAR_CLASSIFIED_DB TO ROLE JAGUAR_CLASSIFIED;
GRANT USAGE ON ALL SCHEMAS IN DATABASE JAGUAR_CLASSIFIED_DB TO ROLE JAGUAR_CLASSIFIED;
GRANT CREATE TABLE ON ALL SCHEMAS IN DATABASE JAGUAR_CLASSIFIED_DB TO ROLE JAGUAR_CLASSIFIED;
```

`GRANT ... ON ALL SCHEMAS IN DATABASE` applies the grant to every schema that exists in the database *right now* — it is not automatically retroactive to schemas created afterward (Snowflake has a separate `GRANT ... ON FUTURE SCHEMAS IN DATABASE` syntax for that case, not used in this lab but worth knowing exists).

## Step 3 — Test Privilege Boundaries

```sql
USE ROLE JAGUAR_CLASSIFIED;
USE DATABASE JAGUAR_CLASSIFIED_DB;
USE SCHEMA PUBLIC;

CREATE TABLE SUPER_SECRET_TBL (id INT);

INSERT INTO SUPER_SECRET_TBL VALUES (1), (10), (30);

GRANT SELECT ON SUPER_SECRET_TBL TO ROLE JAGUAR_GENERAL;
```

```sql
USE ROLE JAGUAR_GENERAL;
SELECT * FROM JAGUAR_CLASSIFIED_DB.PUBLIC.SUPER_SECRET_TBL;
```

**Expected result:** this fails, even though `JAGUAR_GENERAL` was just granted `SELECT` on the table itself. The `SELECT` grant on the table isn't enough on its own — `JAGUAR_GENERAL` also needs `USAGE` on the containing database and schema to even resolve the path to that table, and it was never granted that.

```sql
USE ROLE SYSADMIN;
GRANT USAGE ON DATABASE JAGUAR_CLASSIFIED_DB TO ROLE JAGUAR_GENERAL;
GRANT USAGE ON ALL SCHEMAS IN DATABASE JAGUAR_CLASSIFIED_DB TO ROLE JAGUAR_GENERAL;

USE ROLE JAGUAR_GENERAL;
SELECT * FROM JAGUAR_CLASSIFIED_DB.PUBLIC.SUPER_SECRET_TBL;
```

**Expected result:** now it succeeds, returning the three rows inserted earlier. This is the clearest illustration in the whole lab series of Snowflake's **layered privilege requirement**: reaching any object requires `USAGE` on every container above it (database, then schema) *in addition to* the specific privilege (`SELECT`, `INSERT`, etc.) on the object itself. Missing any one layer blocks access, even if every other layer is granted correctly.

## Step 4 — Cleanup Custom Objects

```sql
USE ROLE SYSADMIN;
DROP DATABASE JAGUAR_CLASSIFIED_DB;

USE ROLE SECURITYADMIN;
DROP ROLE JAGUAR_CLASSIFIED;
DROP ROLE JAGUAR_GENERAL;
```

**Why `SECURITYADMIN` for `DROP ROLE`:** the same reasoning as `CREATE ROLE` in Step 2 — role lifecycle management belongs to `SECURITYADMIN`, not `SYSADMIN`, regardless of which role owns the data objects being cleaned up separately.

## Step 5 — Parent and Child Roles

```sql
USE ROLE SECURITYADMIN;

CREATE ROLE JAGUAR_child;
CREATE ROLE JAGUAR_parent;
GRANT ROLE JAGUAR_child, JAGUAR_parent TO ROLE SYSADMIN;
GRANT ROLE JAGUAR_child, JAGUAR_parent TO USER <your_username>;
```

At this point, `JAGUAR_child` and `JAGUAR_parent` are **peers** — despite the names, neither currently inherits anything from the other.

```sql
USE ROLE SYSADMIN;

GRANT USAGE ON WAREHOUSE JAGUAR_WH TO ROLE JAGUAR_child;
GRANT USAGE ON DATABASE JAGUAR_DB TO ROLE JAGUAR_child;
GRANT USAGE ON SCHEMA JAGUAR_DB.PUBLIC TO ROLE JAGUAR_child;
GRANT CREATE TABLE ON SCHEMA JAGUAR_DB.PUBLIC TO ROLE JAGUAR_child;

USE ROLE JAGUAR_child;
USE WAREHOUSE JAGUAR_WH;
USE DATABASE JAGUAR_DB;
USE SCHEMA JAGUAR_DB.PUBLIC;

CREATE TABLE genealogy (name STRING, age INTEGER, mother STRING, father STRING);

SHOW TABLES LIKE '%genealogy%';
```

**Expected result:** the child role sees its own newly created table.

```sql
USE ROLE JAGUAR_parent;
SHOW TABLES LIKE '%genealogy%';
```

**Expected result:** zero rows. `JAGUAR_parent` was never granted any relationship to `JAGUAR_child` — the naming is purely suggestive at this point; Snowflake has no idea one role is conceptually "above" the other until you say so.

```sql
USE ROLE SECURITYADMIN;
GRANT ROLE JAGUAR_child TO ROLE JAGUAR_parent;

USE ROLE JAGUAR_parent;
SHOW TABLES LIKE '%genealogy%';
```

**Expected result:** now `JAGUAR_parent` sees the `genealogy` table, because `GRANT ROLE JAGUAR_child TO ROLE JAGUAR_parent` made `JAGUAR_parent` inherit everything `JAGUAR_child` can see — including objects `JAGUAR_child` created *before* this grant existed. Role inheritance is retroactive in the sense that it reflects the child's *current* access at query time, not a frozen snapshot from when the grant was made.

## Step 6 — Cleanup

```sql
USE ROLE SYSADMIN;
ALTER WAREHOUSE JAGUAR_WH SET WAREHOUSE_SIZE = XSmall;
ALTER WAREHOUSE JAGUAR_WH SUSPEND;
```

Consider also dropping the practice roles/objects from Step 5 (`genealogy` table, `JAGUAR_child`, `JAGUAR_parent`) if you don't want them lingering in your account — this repository leaves that as your choice since later labs don't depend on them.

## Common Errors and Fixes

### `SQL access control error: Insufficient privileges to operate on role`

You tried `CREATE ROLE`/`DROP ROLE`/`GRANT ROLE ... TO USER` while not on `SECURITYADMIN`. Switch with `USE ROLE SECURITYADMIN;` first.

### `SELECT` on a table fails despite a `GRANT SELECT` on that exact table

Almost always a missing `USAGE` grant on the containing database and/or schema — see Step 3. Check with:

```sql
SHOW GRANTS TO ROLE <role_name>;
```

and confirm `USAGE` on both the database and schema appear alongside the table-level grant.

### A "parent" role doesn't see a "child" role's objects even though the names suggest a hierarchy

Role names are just names — Snowflake enforces no hierarchy from naming alone. Confirm the actual `GRANT ROLE <child> TO ROLE <parent>` statement was run; check with `SHOW GRANTS OF ROLE <child>;` to see everything that role has been granted to.

## Why This Matters in the Real World

This lab's Step 3 — granting `SELECT` on a table but forgetting `USAGE` on its database/schema — is one of the single most common real-world Snowflake access-control support tickets. Understanding that access requires the *entire chain* (warehouse usage to compute, database usage, schema usage, then object-level privilege) rather than just the final object grant will save you real debugging time. Role hierarchies are how most organizations implement least-privilege access at scale: broad functional roles (`ANALYST`, `DATA_ENGINEER`) inherit from narrower object-specific roles, so a person's access can be reasoned about by which functional role(s) they hold, not by auditing hundreds of individual object grants.

## Lab Completion Checklist

- [ ] Inspected existing grants with `SHOW GRANTS TO USER`/`TO ROLE`
- [ ] Created `JAGUAR_CLASSIFIED` and `JAGUAR_GENERAL` roles under `SECURITYADMIN`
- [ ] Reproduced the "SELECT granted but still fails" scenario and fixed it with `USAGE` grants
- [ ] Dropped the classified/general practice objects and roles
- [ ] Built a parent/child role relationship and observed visibility change before/after `GRANT ROLE ... TO ROLE`
- [ ] Warehouse resized to XSmall and suspended

## What You Should Remember

- Privileges are granted to roles, never directly to users; roles are granted to users and to other roles.
- `GRANT ROLE x TO ROLE y` creates inheritance; `GRANT <privilege> ON <object> TO ROLE x` grants access to a specific thing.
- Reaching an object requires `USAGE` on every container above it, plus the object-level privilege — missing either one blocks access.
- Role names carry no inherent hierarchy — only explicit `GRANT ROLE ... TO ROLE ...` statements create inheritance.
- `CREATE ROLE`/`DROP ROLE`/user-role grants require `SECURITYADMIN`; granting privileges on data objects is typically done by the role that owns them (often `SYSADMIN`).
