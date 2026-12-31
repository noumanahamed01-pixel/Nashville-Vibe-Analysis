# System Architecture: Nashville Vibe Analysis

**Document path:** `docs/architecture.md`
**Status:** Updated December 30, 2026
**Scope:** The full pipeline from CSV source to PostgreSQL raw, Python ETL, PostgreSQL core, SQL marts, the Power BI dashboard and the n8n automation, plus the profiling and test layers that guard it.

## 1. Overview

Nashville Vibe Analysis is a three-schema PostgreSQL warehouse built from five Yelp-style CSV extracts. A Python ETL moves data from `raw` to `core`. SQL views in the `mart` schema model it for reporting. Power BI and n8n read the mart. A profiler and a pytest suite check data quality.

The project answers one question: which Nashville businesses should a local association contact first about a drop in ratings between Q3 and Q4 2021.

## 2. Pipeline at a glance

```mermaid
flowchart LR
    A["Five CSV extracts"] -->|"psql \\copy"| B["PostgreSQL Raw"]

    B -->|"Python ETL"| C["PostgreSQL Core"]

    C -->|"SQL views"| D["PostgreSQL Mart"]

    D --> E["Power BI Dashboard"]
    D --> F["n8n Automation"]

    C -.-> G["Python Data Profiler"]
    
    C -.-> H["pytest"]
    D -.-> H
```

## 3. Components

| Path | Layer | Role |
| --- | --- | --- |
| `sql/01_schemas.sql` | Setup | Creates the schemas |
| `sql/02_table_creation.sql` | Raw | Landing tables for the five CSVs |
| `sql/03_importing_dataset.sql` | Raw | Server-side `COPY` alternative. The README uses client-side `\copy` instead |
| `pipeline/transformation.py` | ETL | Loads raw into core in one transaction |
| `sql/04_core_schema_table_creation.sql` | Core | Typed, keyed analytics tables |
| `pipeline/profile.py` | Quality | Profiles the five core tables and returns exit code 1 on failure |
| `sql/05_nashville_mart/` | Mart | Reporting views, built in the order given in section 4.5 |
| `docs/Dashboard.pbix` | Report | Three-page Power BI report |
| `automation/` | Report | n8n workflow export, design notes, diagrams and report SQL |
| `sql/06_checks/01_null_audit.sql` | Quality | Ad hoc audit of `is_open` and `elite` values |
| `tests/test_data_quality.py` | Quality | Nine pytest checks on core and mart |
| `requirements.txt`, `requirements-dev.txt` | Environment | Runtime packages and `pytest` |

## 4. Layers

### 4.1 Source and raw

- Five CSV extracts (`business`, `checkin`, `review`, `tip`, `user`) are loaded with `\copy` from `data/raw/`, which is git-ignored.
- Raw tables use typed columns and primary keys on selected source identifiers.
  Duplicate primary keys and values incompatible with declared data types
  fail during loading. Additional data-quality and semantic validation
  happens in the core and testing layers.
- The load is positional. The 12th column of `user_raw.csv` is `compliment_writer`, while the landing table names it `compliment_writes`.
- Re-importing into a populated raw schema causes key conflicts.

### 4.2 ETL: `pipeline/transformation.py`

- Reads connection settings from `.env` through `python-dotenv`. No credentials are in source files.
- Runs all five loads in a single transaction and prints row counts before and after each table.
- Casts types explicitly and trims whitespace, converting empty strings to `NULL` where it casts. `_rescued_data` is normalised so the text `null` becomes SQL `NULL`.
- **Upserts** (`ON CONFLICT ... DO UPDATE`): `business`, `review`, `checkin`.
- **Full refresh** (`TRUNCATE ... RESTART IDENTITY`, then insert): `tip`, `user`. Tips have no natural key, so a refresh keeps reruns from appending duplicates.
- Expands comma-separated check-in timestamps with `LATERAL unnest(string_to_array(...))` and `SELECT DISTINCT`. This avoids `CardinalityViolation` when the same `(business_id, date)` pair appears twice in a batch. 817,283 raw timestamps reduce to 817,111 distinct pairs.
- On an error it rolls back and re-raises, so the process exits non-zero.

### 4.3 Core schema

| Table | Key | Notes |
| --- | --- | --- |
| `core.business` | `business_id` | `is_open` is `BOOLEAN`, coordinates are `DECIMAL(9,6)` |
| `core.checkin` | `(business_id, date)` | One row per check-in timestamp |
| `core.review` | `review_id` | `stars` is `DECIMAL(2,1)` |
| `core.tip` | `tip_id` (`SERIAL`) | Surrogate key because tips have no natural key |
| `core."user"` | `user_id` | `elite` stays free text. Empty values are stored as `NULL` |

Long text fields (`attributes`, `categories`, `hours`, `text`, `elite`, `friends`) are `TEXT`. 
The core schema does not declare foreign keys. Current tests cover
selected key uniqueness and source-to-mart reconciliation.

Explicit orphan-reference validation is planned as a future improvement.
Potential checks include:

- Reviews referencing nonexistent businesses.
- Check-ins referencing nonexistent businesses.
- Tips referencing nonexistent businesses.
- Reviews referencing nonexistent users.

### 4.4 Profiling: `pipeline/profile.py`

#### **Profiler error handling (`pipeline/profile.py`):**
- Validates required database environment variables before connecting.
- Raises an error if required configuration is missing.
- Records individual table-profiling failures in `failed_tables`.
- Returns `False` when a table or database connection fails.
- The command-line entry point exits with status 1 when profiling fails.


### 4.5 Mart schema

All mart objects are views over `core`. They are scoped to Nashville, TN and a 24-month calendar (January 2020 to December 2021). `00_init.sql` runs `ANALYZE`, checks that city and state values are normalised, and opens a transaction that you finish with `COMMIT;`.

Build order:

1. `01_foundations/`: `00_init`, `01_v_business`, `02_dim_month`, `03_open_rate_summary`
2. `02_hubs/`: `04_bridge_business_category`, `05_business_month`
3. `03_analytics/`: `06_segmentyear`, `07_checkins_hours`
4. `04_insights/`: `08_priority_drop`, `09_rating_bayesian`, `10_elite_comparison`, `11_yearly_star_rating`

Several scripts use `DROP VIEW ... CASCADE`, so rebuild in full order rather than re-running one file.

**Grain per object**

| Object | One row per |
| --- | --- |
| `v_business` | Business (6,968) |
| `dim_month` | Month (24) |
| `business_month` | Business and month (167,232) |
| `bridge_business_category` | Business and category tag |
| `segment_year` | One row per business, reporting year, segment type and segment value. |
| `checkin_hour` | Business, month, weekday and hour |
| `priority` | Business (6,968) |
| `rating_2021` | Business with 2021 reviews |
| `elite_2021` | Business |
| `open_rate_summary` | Whole market (1) |
| `yearly_star_ratings` | Business, year and star (69,680). Use for the star chart only |

**Key rules**

- `business_month` aggregates reviews, check-ins and tips in separate CTEs and joins them to a business-by-month grid, so counts are never multiplied by another table's rows.
- `priority` compares Q3 and Q4 2021. A venue needs at least 20 reviews in each quarter and an integer-exact drop of at least 0.50 stars to be `flagged`. The view computes `welch_t` and `welch_df` from sums and sums of squares. `strong_decline_signal` adds `welch_t <= -1.96`, and `status` is `Strong Signal`, `Flagged` or `Normal`. The cutoff is an unadjusted screening heuristic, not a multiple-testing-adjusted test.
- `rating_2021` shrinks venue means toward the city mean with a prior weight of 20 reviews.
- `elite_2021` labels each 2021 review `listed`, `unlisted` or `unknown`. A NULL `elite` value is `unlisted`. A missing user record is `unknown`. In the reference build, all 44,984 reviews have a user record.
- `open_rate_summary` casts boolean `is_open` to `int` for open and closed counts, counts `NULL` separately, and reports `open_rate_pct_known` over known-status businesses only.

### 4.6 Reporting & Automation

**Power BI.** `docs/Dashboard.pbix` has three pages: Market Overview, Customer Engagement and Business Risk & Actions. Measures sit on the mart (average rating weighted by review volume, low-rating share, Elite and regular share). The priority `status` label comes from SQL, not DAX. The file reads from a local PostgreSQL database and must be pointed at your own server.

**n8n.** `automation/n8n_workflow.json` implements scheduled reporting through two independent report branches.

The workflow follows this execution sequence:

1. **Schedule Trigger:** Initiates the workflow according to its configured weekly schedule.
2. **Row-count validation:** Two PostgreSQL nodes retrieve the row counts for `mart.segment_year` and the flagged records in `mart.priority`.
3. **Conditional validation:** The IF node uses an AND operator to check that both row counts are greater than zero. Both conditions must pass before reporting continues.
4. **Failure handling:** If either count is zero, execution follows the false output to Stop and Error, displaying the message `Rows count mismatch`.
5. **Segment Year report:** Executes the Segment Year SQL query, limited to 500 records. Its results are independently sent to Google Sheets and Convert to File.
6. **Priority report:** Executes the Q3–Q4 Priority query for flagged businesses. Its results are independently sent to Google Sheets and Convert to File.
7. **CSV delivery:** Each CSV conversion branch passes through a Wait node before its Gmail node sends the corresponding report attachment.

The workflow maintains separate Google Sheets destinations and email deliveries for the two reports. The CSV conversion nodes receive the PostgreSQL query results directly rather than depending on the output of the Google Sheets nodes.

The report SQL is maintained in the workflow, with reference copies stored under `automation/sql/`.

**Execution limitations:**
- The Segment Year report is limited to 500 records per execution.
- The underlying dataset is historical, so scheduled executions can resend and append the same report data.
- The current workflow does not implement incremental extraction, duplicate prevention or new-source-batch detection.
- The two reporting branches have independent delivery paths. A failure in one branch does not necessarily mean the other branch's delivery has failed.

### 4.7 Tests

`tests/test_data_quality.py` runs nine checks against a built database: mart grain (6,968 × 24 = 167,232), key uniqueness in three core tables, review reconciliation between mart and source, the 44,984 total in `elite_2021`, star range 1 to 5, non-negative counts, open-rate bucket reconciliation, positive `welch_df`, and valid `status` values. Run with `pip install -r requirements-dev.txt` and `pytest -v`. Two assertions hard-code totals for the reference extract.

## 5. Run order

1. Create the schemas and raw tables, then `\copy` the five CSVs.
2. Create the core tables.
3. Run `python -m pipeline.transformation`.
4. Run `python -m pipeline.profile core` and confirm exit code 0.
5. Run the mart scripts in the order in section 4.5, then `COMMIT;`.
6. Run `pytest -v`.
7. Refresh Power BI and import the n8n workflow.

## 6. Technologies

| Technology | Use |
| --- | --- |
| PostgreSQL 16 | Raw, core and mart schemas |
| SQL | DDL, views, aggregation, Welch statistics |
| Python 3.12 | ETL and profiling with `psycopg2`, `python-dotenv` and `pandas` |
| pytest | Data quality tests |
| Power BI | Dashboard and DAX measures |
| n8n | Scheduled validation and report delivery |
| Git | Version control with `.env` and `data/` excluded |

## 7. Security and governance

- Database credentials live only in a local `.env`, which is git-ignored along with `data/`.
- The n8n export must contain no credentials, OAuth tokens, spreadsheet IDs or recipient addresses. Check it before committing.
- Source datasets are not distributed. `docs/Dashboard.pbix` embeds imported mart data (business names and coordinates, no review text), so check the source dataset's terms before redistributing it.
- Raw tables are never edited in place. All cleaning happens on the way into core.

## 8. Known limitations and next steps

- The data is a historical extract. A schedule does not create new data, so recurring n8n runs can resend the same report.
- Open status is a single snapshot.
- Only 71 of 6,968 listings meet the quarterly volume rule.
- The idempotency check (run the transformation twice and compare counts) is still to do.
- Tests run against the reference extract. Synthetic-input unit tests and a CI run with a PostgreSQL service container are planned.