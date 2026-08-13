# Appendix — Commonly Used Commands & File Paths

This appendix collects reference material the original training material called out separately rather than repeating inline in every lab: `PUT`/`GET` path syntax quirks on Windows, and a pointer to the consolidated command reference in this repository.

## File Paths With PUT and GET on Windows

`PUT` and `GET` (SnowSQL-only — see [Lab 03](03-lab-03-snowsql.md) and [Lab 09](09-lab-09-loading-unloading-data.md)) expect a `file://` URI. Windows paths need special handling because backslashes and spaces both interact awkwardly with URI syntax.

**No spaces in the path** — use a plain backslash-separated path with no quoting required:

```sql
PUT file://Z:\SnowFlake\region.tbl @loadfiles;
```

**Spaces in the path** — quote the whole URI, and switch to forward slashes:

```sql
PUT 'file://Z:/SnowFlake/Fund Training/*.json' @Loadfiles;
```

The general rule: if any directory or file name in the path contains a space, quote the entire `file://...` string and use forward slashes throughout, rather than mixing backslashes with a quoted string. On macOS/Linux, standard POSIX paths work in both `PUT` and `GET` without this complication:

```sql
PUT file:///Users/yourname/snowflake/region.tbl @loadfiles;
GET @loadfiles file:///Users/yourname/snowflake/downloads/;
```

## Where to Find Everything Else

The original appendix noted that certain commands are used so frequently across labs that repeating their full explanation in every lab would be redundant. This repository handles that the same way, but consolidated into two dedicated references instead of a short appendix list:

- [`docs/snowflake-cheat-sheet.md`](snowflake-cheat-sheet.md) — every frequently used command grouped by category (session context, warehouses, databases, schemas, tables, views, loading, stages, file formats, roles/grants, JSON, streams/tasks, Time Travel, `SHOW`/`DESCRIBE`, troubleshooting).
- [`sql/useful-commands.sql`](../sql/useful-commands.sql) — the same commands as copy-paste-ready SQL, for pasting directly into a worksheet.

If you're looking for the syntax of something you've seen in an earlier lab but don't remember the details of, check the cheat sheet first before searching back through individual lab docs.
