# Snowflake Fundamentals

This is the primer to read before starting Lab 01. It covers the vocabulary and architecture concepts that every later lab assumes you already know. If you've used a traditional database (PostgreSQL, SQL Server, MySQL) before, the SQL will feel familiar — what's different is how Snowflake separates storage from compute, and the object hierarchy it uses to organize everything.

## What Snowflake Is

Snowflake is a cloud-based data platform, most commonly used as a data warehouse: a place to store large amounts of structured and semi-structured data and run analytical queries against it. It runs on top of a public cloud provider (AWS, Azure, or GCP — you pick one when you create an account) but you never manage servers, disks, or clusters directly. You write SQL; Snowflake manages the infrastructure underneath it.

The feature that most distinguishes Snowflake from older data warehouses is that **storage and compute are billed and scaled independently**. You can have a large amount of data sitting in Snowflake costing only storage fees, and only pay for compute for the minutes you're actually running queries against it.

## Snowflake Architecture

Snowflake's architecture has three independent layers:

```text
                    SNOWFLAKE
                        |
        +---------------+---------------+
        |               |               |
     STORAGE          COMPUTE      CLOUD SERVICES
   (your data,     (virtual        (query parsing,
    columnar,       warehouses     optimization,
    compressed)      run your      security,
                      queries)      metadata,
                                    infrastructure
                                    management)
```

* **Storage** holds your actual data. Snowflake compresses and organizes it into a columnar format automatically. You don't choose a storage engine or manage files.
* **Compute** is provided by **virtual warehouses** — clusters of compute resources that execute your queries. You can have many warehouses of different sizes running against the same stored data at the same time, and none of them "own" the data.
* **Cloud Services** is the layer you rarely interact with directly. It handles authentication, query optimization, infrastructure management, and metadata — including some queries that can be answered from metadata alone without ever touching a warehouse (you'll see this in Lab 05).

Because compute and storage are separate, a virtual warehouse is never "inside" a database — it's a separate resource that you point at whatever database and schema you're currently working in.

```text
                 Storage   Compute   Cloud
                    |         |      Services
                    |    Virtual
                    |    Warehouse
```

### Object Hierarchy

Everything you create in Snowflake lives inside a hierarchy. Warehouses are a sibling of this hierarchy, not a part of it — they provide the compute power that lets you interact with the objects below, but they don't organize or contain them.

```text
ACCOUNT
│
├── WAREHOUSE            (compute — not nested in a database)
│
└── DATABASE
    │
    └── SCHEMA
        │
        ├── TABLE
        ├── VIEW
        ├── STAGE
        └── FILE FORMAT
```

**A virtual warehouse is not contained inside a database.** Warehouses provide compute. Databases organize stored objects. You will regularly switch which database and schema you're pointed at while continuing to use the same warehouse, and vice versa.

## Key Objects and Terms

* **Account** — your organization's Snowflake instance, identified by an account URL like `https://xy12345.snowflakecomputing.com`.
* **Database** — a top-level container for schemas. An account can have many databases.
* **Schema** — a container for tables, views, stages, file formats, and other objects, inside a database. A table name only has to be unique within its schema — you can have a `LINEITEM` table in ten different schemas.
* **Table** — where structured (or semi-structured) data actually lives, organized in rows and columns.
* **View** — a saved query that behaves like a table when you `SELECT` from it, without storing its own copy of the data (except materialized views — see Lab 06).
* **Warehouse** — a named unit of compute (a "virtual warehouse") that you assign work to. Sized from `X-Small` up through multi-node sizes; billed in Snowflake credits per second while running.
* **Role** — a named collection of privileges. Users are granted roles, and roles are granted privileges on objects. See Lab 14 for the full model.
* **User** — a login identity. A user can be granted one or more roles, and switches between them during a session.
* **Session** — a single connected worksheet, SnowSQL invocation, or driver connection. Each session has its own current role, warehouse, database, and schema — this is why closing and reopening a worksheet in Lab 06 makes a temporary table (session-scoped) disappear while a transient table (not session-scoped) stays visible.
* **Worksheet** — Snowsight's SQL editor tab. Each worksheet is backed by its own session.
* **Stage** — a named location (internal to Snowflake, or external in cloud storage) that holds files before they're loaded into a table, or after they've been unloaded from one. Covered in depth in Lab 09.
* **File Format** — a named, reusable definition of how to parse a file (delimiter, compression, header handling, etc.) used by `COPY INTO`.

### Current Context

At any moment, a session has a **current context**: the role, warehouse, database, and schema that unqualified SQL statements will use. You set it with `USE` statements:

```sql
USE ROLE SYSADMIN;
USE WAREHOUSE JAGUAR_WH;
USE DATABASE JAGUAR_DB;
USE SCHEMA PUBLIC;
```

You can always check your current context with:

```sql
SELECT
    CURRENT_USER(),
    CURRENT_ROLE(),
    CURRENT_WAREHOUSE(),
    CURRENT_DATABASE(),
    CURRENT_SCHEMA();
```

You'll run this exact query at the start of nearly every lab in this repository — it's the fastest way to confirm you're pointed at the right objects before running anything that changes data.

### Fully Qualified Names

Every object can be referred to by its **fully qualified name**: `DATABASE.SCHEMA.OBJECT`. If you don't qualify a name, Snowflake resolves it using your current context. These two queries return the same rows, but only if your context is already set to `SNOWFLAKE_SAMPLE_DATA.TPCH_SF1`:

```sql
-- Relies on current context already being SNOWFLAKE_SAMPLE_DATA.TPCH_SF1
SELECT * FROM ORDERS;
```

```sql
-- Works from any context, because the full path is spelled out
SELECT *
FROM SNOWFLAKE_SAMPLE_DATA.TPCH_SF1.ORDERS;
```

Fully qualifying names is slightly more typing but removes an entire class of "works on my worksheet, fails on yours" bugs — it's the safer habit, and this repository uses it whenever a query crosses out of your own database.

## What's Next

With this vocabulary in place, move on to [Lab 01 — Take a Quick Test Drive](01-lab-01-test-drive.md), where you'll create your first warehouse, database, and table and run your first queries against Snowflake's built-in sample data.
