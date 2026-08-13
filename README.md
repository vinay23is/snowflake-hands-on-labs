# Snowflake Hands-On Labs

A practical, self-contained guide to learning Snowflake by doing. This repository turns an 18-lab classroom training package into a repeatable, beginner-friendly playbook: every lab has a written walkthrough that explains the *why* behind each command, a ready-to-run SQL script, and a way to check that what you did actually worked.

It is meant to be used two ways: as a step-by-step lab companion while you are actively working through the exercises in a Snowflake account, and afterward as a standing reference you come back to when you forget the syntax for a stage, a task, or a masking policy.

## Overview

The material walks through Snowflake from first login to cost monitoring: creating warehouses and databases, writing queries against the TPC-H/TPC-DS sample datasets, understanding the three layers of caching, loading and unloading structured data, working with semi-structured JSON, automating pipelines with streams-adjacent task trees, writing UDFs and stored procedures, managing roles and privileges, and using Time Travel and zero-copy cloning to protect data. It closes with warehouse sizing trade-offs and how to monitor credit and storage usage.

The original training material was written for a live classroom with an instructor-provisioned account, a shared `TRAINING_ROLE`, and a shared `TRAINING_DB` database that a personal Snowflake account will not have. This repository calls out every place that matters and provides a runnable substitute (see [Important Environment Note](#important-environment-note) below).

## Topics Covered

Snowflake architecture (storage, compute, cloud services separation) and object hierarchy; virtual warehouses and warehouse sizing; databases, schemas, tables (permanent, temporary, transient), and views (standard, secure, materialized); querying fundamentals (`WHERE`, `GROUP BY`, `JOIN`, `PIVOT`, subqueries); query profiling and the `EXPLAIN` plan; the three Snowflake caches (metadata, warehouse/data, query result); data loading and unloading (stages, file formats, `COPY INTO`, `PUT`/`GET`); semi-structured data (`VARIANT`, `OBJECT`, `ARRAY`, `FLATTEN`, `LATERAL`, colon notation); tasks and task trees for scheduling; built-in scalar/aggregate/window/table functions and high-performance approximation functions (`HLL`, `APPROX_PERCENTILE`); user-defined functions and stored procedures (SQL and JavaScript); access control (roles, privilege grants, role hierarchies); Time Travel, `UNDROP`, and zero-copy cloning; and billing, credits, and usage monitoring.

## Repository Structure

```text
docs/     One Markdown lesson per lab: concepts, step-by-step instructions,
          exercises with explained solutions, corrections, troubleshooting,
          and a completion checklist. Start with 00-snowflake-fundamentals.md.
sql/      One executable .sql file per lab, meant to be pasted into a
          Snowsight worksheet. Comments only — the teaching content lives in docs/.
data/     The small supplementary data files this repository provides so
          labs that depended on classroom-only data can still be completed.
assets/   Reserved for diagrams/screenshots; none were carried over from the
          source material because none were useful outside the original
          classroom UI.
```

## How to Use This Repository

1. Read [`docs/00-snowflake-fundamentals.md`](docs/00-snowflake-fundamentals.md) if you are new to Snowflake's architecture and terminology.
2. Work through the labs in order — later labs assume objects created in earlier ones (`JAGUAR_WH`, `JAGUAR_DB`, `JAGUAR_DB.JAGUAR_SCHEMA.MEMBERS`, etc.).
3. For each lab, read the doc first, then execute the matching file in `sql/` inside a Snowsight worksheet.
4. Use each lab's **Expected Results** and **Verify Your Work** sections to confirm you're on track before moving on.
5. If something errors, check that lab's **Common Errors and Fixes** section, then [`docs/troubleshooting.md`](docs/troubleshooting.md) for account-wide issues.
6. Use [`docs/snowflake-cheat-sheet.md`](docs/snowflake-cheat-sheet.md) for quick syntax lookup, and [`docs/final-review.md`](docs/final-review.md) to test your recall once you've finished.

## Prerequisites

* A Snowflake account you can sign in to (a [free trial](https://signup.snowflake.com/) works for every lab except the ACCOUNTADMIN-only pieces of Lab 18).
* Access to Snowsight (Snowflake's web UI) — every lab can be completed through Snowsight; SnowSQL (the CLI) is only required for the optional Lab 03 and for `GET`/`PUT` in Lab 09.
* Comfort with basic SQL (`SELECT`, `WHERE`, `JOIN`, `GROUP BY`). No prior Snowflake-specific knowledge is assumed — that's what `00-snowflake-fundamentals.md` and each lab's **Concepts Before You Start** section are for.
* A role with enough privileges to create warehouses, databases, and roles. `SYSADMIN` covers almost everything in this repository; the few steps that genuinely need `SECURITYADMIN` or `ACCOUNTADMIN` are called out and explained inline.

## Lab Index

| Lab | Topic | Documentation | SQL |
| --- | ----- | -------------- | --- |
| 01 | Take a Quick Test Drive | [docs/01-lab-01-test-drive.md](docs/01-lab-01-test-drive.md) | [sql/lab-01.sql](sql/lab-01.sql) |
| 02 | Work with Storage and Compute | [docs/02-lab-02-storage-and-compute.md](docs/02-lab-02-storage-and-compute.md) | [sql/lab-02.sql](sql/lab-02.sql) |
| 03 | Understanding and Working with SnowSQL *(optional)* | [docs/03-lab-03-snowsql.md](docs/03-lab-03-snowsql.md) | [sql/lab-03.sql](sql/lab-03.sql) |
| 04 | Explore Snowsight | [docs/04-lab-04-explore-snowsight.md](docs/04-lab-04-explore-snowsight.md) | [sql/lab-04.sql](sql/lab-04.sql) |
| 05 | Explore Snowflake Caching | [docs/05-lab-05-caching.md](docs/05-lab-05-caching.md) | [sql/lab-05.sql](sql/lab-05.sql) |
| 06 | Work with Database Objects | [docs/06-lab-06-database-objects.md](docs/06-lab-06-database-objects.md) | [sql/lab-06.sql](sql/lab-06.sql) |
| 07 | Practicing Query Fundamentals | [docs/07-lab-07-query-fundamentals.md](docs/07-lab-07-query-fundamentals.md) | [sql/lab-07.sql](sql/lab-07.sql) |
| 08 | Review the Query Profile | [docs/08-lab-08-query-profile.md](docs/08-lab-08-query-profile.md) | [sql/lab-08.sql](sql/lab-08.sql) |
| 09 | Loading and Unloading Structured Data | [docs/09-lab-09-loading-unloading-data.md](docs/09-lab-09-loading-unloading-data.md) | [sql/lab-09.sql](sql/lab-09.sql) |
| 10 | Introduction to Tasks | [docs/10-lab-10-tasks.md](docs/10-lab-10-tasks.md) | [sql/lab-10.sql](sql/lab-10.sql) |
| 11 | Snowflake Functions | [docs/11-lab-11-functions.md](docs/11-lab-11-functions.md) | [sql/lab-11.sql](sql/lab-11.sql) |
| 12 | Create User-Defined Functions and Stored Procedures | [docs/12-lab-12-udfs-stored-procedures.md](docs/12-lab-12-udfs-stored-procedures.md) | [sql/lab-12.sql](sql/lab-12.sql) |
| 13 | Use High-Performing Functions | [docs/13-lab-13-high-performing-functions.md](docs/13-lab-13-high-performing-functions.md) | [sql/lab-13.sql](sql/lab-13.sql) |
| 14 | Access Control and User Management | [docs/14-lab-14-access-control.md](docs/14-lab-14-access-control.md) | [sql/lab-14.sql](sql/lab-14.sql) |
| 15 | Explore Semi-Structured JSON Data | [docs/15-lab-15-semi-structured-json.md](docs/15-lab-15-semi-structured-json.md) | [sql/lab-15.sql](sql/lab-15.sql) |
| 16 | Continuous Data Protection | [docs/16-lab-16-continuous-data-protection.md](docs/16-lab-16-continuous-data-protection.md) | [sql/lab-16.sql](sql/lab-16.sql) |
| 17 | Determine Appropriate Warehouse Sizes | [docs/17-lab-17-warehouse-sizing.md](docs/17-lab-17-warehouse-sizing.md) | [sql/lab-17.sql](sql/lab-17.sql) |
| 18 | Monitor Billing & Usage Information | [docs/18-lab-18-billing-and-usage.md](docs/18-lab-18-billing-and-usage.md) | [sql/lab-18.sql](sql/lab-18.sql) |
| 19 | Appendix — Commonly Used Commands & File Paths | [docs/19-appendix.md](docs/19-appendix.md) | — |

Additional references: [`docs/snowflake-cheat-sheet.md`](docs/snowflake-cheat-sheet.md), [`docs/troubleshooting.md`](docs/troubleshooting.md), [`docs/final-review.md`](docs/final-review.md), [`sql/useful-commands.sql`](sql/useful-commands.sql).

## Important Environment Note

The source training material was written for a live classroom account with two pieces of shared state that a personal Snowflake account will not have:

* **`TRAINING_ROLE`** — a role created and pre-granted privileges by the instructor. Every instruction in this repository uses **`SYSADMIN`** instead, per the note included with the original material ("Please use System admin role in place of training role"). `SYSADMIN` is a built-in role with broad rights to create and manage warehouses, databases, and other objects, which covers nearly everything in these labs. The handful of steps that genuinely require `SECURITYADMIN` (role and grant management) or `ACCOUNTADMIN` (account-level billing views) are called out explicitly in the relevant lab, with an explanation of why that role is required.
* **`TRAINING_DB`** — a shared database the instructor pre-loaded with data (an external stage, TPC-H copies, and a weather dataset) that only existed inside the classroom account. Labs 02, 09, 10, 15, 16, and 18 reference it. Each of those docs explains the substitute this repository uses — almost always Snowflake's built-in `SNOWFLAKE_SAMPLE_DATA` share (present in every account) or a small data file provided in `data/`.

Object names such as `JAGUAR_WH`, `JAGUAR_DB`, and the username `JAGUAR` come directly from the source material (an animal name assigned per student) and are kept as-is so the lab instructions stay recognizable — substitute your own username anywhere a lab runs `ALTER USER`.
