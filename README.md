# Nashville Vibe Analysis

![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-336791?logo=postgresql&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)
![Tests](https://img.shields.io/badge/tests-pytest-0A9EDC?logo=pytest&logoColor=white)
![Power BI](https://img.shields.io/badge/Power%20BI-Dashboard-F2C811?logo=powerbi&logoColor=black)
![n8n](https://img.shields.io/badge/n8n-Automation-EA4B71)
![License](https://img.shields.io/badge/License-MIT-green)

**Which Nashville businesses should a local association contact first about a drop in customer ratings?**

An analytics-engineering project on Yelp-style Nashville data. Five CSV extracts are loaded into PostgreSQL, cleaned into a typed core schema by a Python ETL, modelled as SQL views (the mart), and served to a three-page Power BI dashboard and a scheduled n8n workflow. In a scenario with time for three owner calls, **71 of 6,968 listings** had at least 20 reviews in each of Q3 and Q4 2021. **Four** met the decline threshold, and **one** business, Ruby Sunshine, also crossed the additional unadjusted statistical screening threshold.

[Pipeline](#pipeline) · [Results](#the-first-three-calls) · [Dashboard](#power-bi-dashboard) · [Data model](#data-model) · [Methodology](#statistical-and-sql-methodology) · [Profiling](#data-profiling) · [Tests](#data-quality-and-validation-tests) · [Automation](#automation) · [Challenges](#challenges-and-how-i-solved-them) · [Reproduce](#reproduce-the-analysis) · [Limitations](#limitations)

## At a glance

| | |
| --- | --- |
| **Scope** | 6,968 Nashville, TN listings, January 2020 to December 2021 |
| **Activity in scope** | 79,692 reviews, 58,949 check-ins, 3,583 tips |
| **Core schema** | 6,971 businesses, 817,111 check-ins, 451,571 reviews, 52,503 tips, 180,431 users |
| **Stack** | PostgreSQL 16, Python 3.12 (psycopg2, pandas), SQL views, Power BI (DAX), n8n, pytest |
| **Quality gates** | `pipeline/profile.py` (exit code 1 on failure) and 9 pytest checks in `tests/test_data_quality.py` |

## Power BI dashboard

The report has three pages. [`docs/Dashboard.pbix`](docs/Dashboard.pbix) is included in the repository for local exploration. It reads from a local PostgreSQL database, so point its data source at your own `nashville_vibe` database after you build the mart. There is no published Power BI Service link.

### 1. Market Overview
How big is the market and how did activity move over two years? KPI cards, business density map, monthly reviews against check-ins, and the star distribution.

![Market Overview page](docs/img/01_market_overview.png)

### 2. Customer Engagement
When do people check in, and how do ratings behave? A weekday by hour check-in heatmap, review volume against rating, Bayesian-adjusted rankings, and the monthly share of one- and two-star reviews.

![Customer Engagement page](docs/img/02_customer_engagement.png)

### 3. Business Risk and Actions
The decision page. A flagged shortlist from `mart.priority` with Q3 and Q4 means, the change, a Welch t-statistic and a status, plus a monthly trend for the selected venue.

![Business Risk and Actions page](docs/img/03_business_risk_actions.png)

## Pipeline

```mermaid
flowchart LR
    A["CSV source<br/>5 extracts"] --> B["PostgreSQL raw"]
    B -->|"Python ETL<br/>pipeline/transformation.py"| C["PostgreSQL core"]
    C --> D["SQL marts<br/>schema: mart"]
    D --> E["Power BI dashboard"]
    D --> F["n8n automation"]
    C -.-> G["pipeline/profile.py"]
    D -.-> H["pytest checks"]
```

| Layer | What happens |
| --- | --- |
| **raw** | Five CSVs are loaded with `\copy`. Columns are lightly typed and keyed on source identifiers. |
| **core** | [`pipeline/transformation.py`](pipeline/transformation.py) runs all loads in one transaction with explicit casts, whitespace and empty-string cleanup, and upserts. Check-in timestamp lists (6,178 rows) expand to 817,111 distinct business and timestamp pairs. |
| **mart** | SQL views for Nashville, TN with a 24-month calendar. Reviews, tips and check-ins are aggregated separately before they join the business-month grid. |
| **report** | Power BI reads the mart. n8n reads `mart.segment_year` and `mart.priority`. |

Design details are in [`docs/architecture.md`](docs/architecture.md).

## The first three calls

The [priority view](sql/05_nashville_mart/04_insights/08_priority_drop.sql) requires at least 20 reviews in **each** quarter and a decline of at least 0.50 stars, measured as Q4 mean minus Q3 mean. The three-call limit is a scenario assumption.

| Venue | ZIP | Reviews, Q3 / Q4 | Q3 stars | Q4 stars | Change |
| --- | --- | ---: | ---: | ---: | ---: |
| Ruby Sunshine | 37212 | 25 / 21 | 3.880 | 2.952 | −0.928 |
| Butcher & Bee | 37206 | 20 / 20 | 4.550 | 3.700 | −0.850 |
| Frothy Monkey | 37219 | 31 / 25 | 3.419 | 2.720 | −0.699 |

A fourth venue, Redheaded Stranger (−0.61), is also flagged. Only Ruby Sunshine has a strong decline signal (Welch t = −2.16).

At Ruby Sunshine, one- and two-star reviews rose from 5 of 25 to 9 of 21. Seven Q4 reviews mentioned the waitlist, including three low ratings. **How did guests who joined online know whether to check in again on arrival?** That is a useful question for the owner. The reviews alone cannot establish the cause.

```sql
SELECT b.business_name, b.zip_code, p.prior_n, p.recent_n,
       round(p.prior_mean, 3) AS q3_stars,
       round(p.recent_mean, 3) AS q4_stars,
       round(p.delta_stars, 3) AS change_stars,
       p.status
FROM mart.priority AS p
JOIN mart.v_business AS b USING (business_id)
WHERE p.flagged
ORDER BY p.delta_stars, p.recent_n DESC, p.business_id
LIMIT 3;
```

## What changed across the city

| Metric | 2020 | 2021 |
| --- | ---: | ---: |
| Reviews | 34,708 | 44,984 |
| Mean stars per review | 3.914 | 3.798 |
| One- and two-star share | 21.32% | 24.30% |
| Recorded check-ins | 26,730 | 32,219 |
| Listings with reviews | 4,164 | 4,106 |

Review volume grew 29.6% while 58 fewer listings received a review. Comparing the same venues in both years would separate changes in the mix of businesses from changes within each venue.

## Data model

![Power BI data model](docs/img/power_bi_data_model.png)

Every mart object has one stated grain, which matters because Power BI sums whatever rows it receives.

| Object | One row per | Used for |
| --- | --- | --- |
| `mart.v_business` | Business (6,968) | Names, ZIP, location, open status |
| `mart.dim_month` | Month (24) | Calendar, Jan 2020 to Dec 2021 |
| `mart.business_month` | Business and month (167,232) | Reviews, star counts n1 to n5, check-ins, tips |
| `mart.bridge_business_category` | Business and category tag | Category analysis |
| `mart.segment_year` | Business, year, segment type and segment | Business-level annual records for ZIP and category analysis |
| `mart.checkin_hour` | Business, month, weekday and hour | Check-in heatmap |
| `mart.priority` | Business (6,968) | Q3 to Q4 decline screen |
| `mart.rating_2021` | Business with 2021 reviews | Bayesian-adjusted ranking |
| `mart.elite_2021` | Business | Elite and regular reviewer contrast |
| `mart.open_rate_summary` | Whole market (1) | Open Rate KPI |
| `mart.yearly_star_ratings` | Business, year and star (69,680) | Star distribution chart only |

**Grain rule.** Never compute an average or Open Rate from `mart.yearly_star_ratings`. It repeats each business ten times (6,968 × 2 years × 5 stars).

## Statistical and SQL methodology

### `mart.priority`: Q3 vs Q4 2021 decline screen
Source: [`08_priority_drop.sql`](sql/05_nashville_mart/04_insights/08_priority_drop.sql).

- **Eligibility.** A venue needs `>= 20` reviews in each quarter.
- **Decline rule.** `drop_at_least_half` tests for a drop of at least 0.50 stars with integer arithmetic on star sums and review counts, so there is no floating-point rounding at the boundary.
- **Test statistic.** Quarterly means and variances come from sums and sums of squares over `mart.business_month`. The view returns the Welch t-statistic (`welch_t`) and the Welch–Satterthwaite degrees of freedom (`welch_df`).
- **Flags.** `flagged` is eligible and `drop_at_least_half`. `strong_decline_signal` (replacing `high_confidence_flag`) is `flagged` with `welch_t <= -1.96`.
- **Status.** SQL generates `status`: `Strong Signal`, `Flagged` or `Normal`. Power BI and n8n read the same label.

> **Interpretation.** `welch_t <= -1.96` is an unadjusted heuristic screening cutoff, not a formal multiple-testing-adjusted significance test. It is applied to 71 eligible venues without correction, and it uses a normal-approximation cutoff although each quarter has only 20 to 31 reviews. Use it to rank follow-up, not to claim significance.

### `mart.elite_2021`: NULL handling audit
Audited across the 44,984 Nashville reviews from 2021 with 1 to 5 stars:

| Reviewer `elite` value | Rows | Share | Classified as |
| --- | ---: | ---: | --- |
| SQL `NULL` | 34,875 | 77.5% | `unlisted` (intentional: an empty Elite list means the reviewer was never Elite) |
| Non-null Elite-year string | 10,109 | 22.5% | `listed` if the string includes 2021, otherwise `unlisted` |
| Missing user record (`u.user_id IS NULL`) | 0 | 0% | would be `unknown` (guarded by `unknown_n`) |
| Blank string or `'none'` | 0 | 0% | not present |

Empty Elite values are stored as SQL `NULL` in `core."user"`. Because many Elite-year strings name years other than 2021, the 10,109 rows are not all `listed`. Elite-listed reviewers wrote about 20.7% of 2021 reviews with a known reviewer status.

### `mart.open_rate_summary`: boolean status handling
Boolean `is_open` is cast to `int` for the open and closed counts, and `NULL` is counted separately, so a missing status is never counted as closed. The view returns `open_businesses`, `closed_businesses` and `unknown_status_businesses`, and the three always sum to `total_businesses`. `open_rate_pct_known` divides open businesses by known-status businesses only. Open status is a single snapshot, not status during 2020 and 2021.

### Other methods
- **Small-sample adjustment.** [`rating_2021`](sql/05_nashville_mart/04_insights/09_rating_bayesian.sql) shrinks each venue toward the city mean: `(star_sum + 20 × city_mean) / (review_n + 20)`. A 4.9 on a handful of reviews no longer outranks a 4.6 on hundreds.
- **Counting rule.** A venue can carry several category tags. For the combined Bars or Restaurants group, a direct join counts 48,112 reviews in 2021. Selecting venues with `EXISTS` counts 33,884. The difference comes from 585 listings with both tags.

## Power BI measures

Measures sit on top of the mart so the report does not re-derive business rules. The priority `status` label is produced in SQL (`mart.priority.status`), not in DAX.

```dax
-- Weighted by review volume, not an average of venue averages
Average_Rating =
DIVIDE(SUM('mart business_month'[stars_n]), SUM('mart business_month'[review_n]), 0)

low_rating_share =
DIVIDE(
    SUM('mart business_month'[n1]) + SUM('mart business_month'[n2]),
    SUM('mart business_month'[n1]) + SUM('mart business_month'[n2])
      + SUM('mart business_month'[n3]) + SUM('mart business_month'[n4])
      + SUM('mart business_month'[n5])
)

Elite% =
DIVIDE(
    SUM('mart elite_2021'[listed_n]),
    SUM('mart elite_2021'[listed_n]) + SUM('mart elite_2021'[unlisted_n])
)

Regular% =
DIVIDE(
    SUM('mart elite_2021'[unlisted_n]),
    SUM('mart elite_2021'[listed_n]) + SUM('mart elite_2021'[unlisted_n])
)

Investigation_Subtitle =
"Immediate action items for " & SELECTEDVALUE('mart v_business'[Business], "selected business")
```

Supporting columns on 
The following calculated columns are used in the
`mart business_month` table.

```dax
year =
YEAR('mart business_month'[month_start])

month_num =
MONTH('mart business_month'[month_start])

n1&n2_rating =
'mart business_month'[n1] + 'mart business_month'[n2]
```
## Data profiling

[`pipeline/profile.py`](pipeline/profile.py) profiles the five core tables (`business`, `checkin`, `review`, `tip`, `user`). It reports column counts, row counts, null counts and percentages, and full-row duplicate counts.

- Validates the `.env` credentials before connecting.
- Quotes identifiers safely, so the reserved name `"user"` works.
- Rolls back the transaction when a table fails to profile.
- Tracks `failed_tables` and prints them in the summary.
- Exits with code 1 on any failure, so a scheduler or CI job sees it.

```bash
python -m pipeline.profile core
```

Duplicate counts compare whole rows. Key uniqueness for `core.business`, `core.review` and `core."user"` is asserted by the test suite below.

## Data quality and validation tests

[`tests/test_data_quality.py`](tests/test_data_quality.py) runs nine pytest checks against the built database.

| Test | Asserts |
| --- | --- |
| `test_business_month_grain_and_row_count` | `mart.business_month` has 6,968 × 24 = 167,232 rows and all `(business_id, month_start)` keys are distinct |
| `test_core_primary_keys_unique` | No duplicate keys in `core.business`, `core.review` and `core."user"` |
| `test_review_count_reconciliation` | Mart review total equals Nashville reviews in `core.review` for 2020–2021 (79,692 in the reference build) |
| `test_elite_2021_total_reviews` | `mart.elite_2021` accounts for all 44,984 Nashville 2021 reviews |
| `test_review_stars_valid_range` | Every `core.review.stars` value is non-null and between 1 and 5 |
| `test_business_month_non_negative_counts` | `review_n` is never NULL or negative |
| `test_open_rate_summary_reconciles` | Open, closed and unknown businesses sum to `total_businesses` |
| `test_priority_welch_df_positive` | `welch_df` is positive wherever it is populated |
| `test_priority_status_values` | `status` contains only `Strong Signal`, `Flagged` or `Normal` |

```bash
pip install -r requirements-dev.txt
pytest -v
```

The tests read `.env` from the repository root and need the mart from the [build steps](#reproduce-the-analysis). Two checks hard-code reference-extract totals (167,232 and 44,984), so a different extract fails them by design.

![pytest run](tests/tested.png)

## Automation

[`automation/n8n_workflow.json`](automation/n8n_workflow.json) contains the exported n8n workflow. Credentials, spreadsheet identifiers and recipient addresses must be configured with your own values before execution.

![n8n workflow](automation/diagrams/n8n_workflow_redesigned.png)

The workflow automates the scheduled delivery of two PostgreSQL reports.

### Workflow execution

1. **Schedule Trigger:** Starts the workflow on its configured weekly schedule.
2. **Data validation:** Two PostgreSQL nodes retrieve row counts for `mart.segment_year` and the flagged records in `mart.priority`.
3. **IF validation gate:** Uses an AND condition to check that both row counts are greater than zero. Both conditions must pass for reporting to continue.
4. **Failure handling:** If either count is zero, the workflow follows the false output and triggers Stop and Error with the message `Rows count mismatch`.
5. **Segment Year branch:** Retrieves up to 500 records from `mart.segment_year`, appends them to its Google Sheets destination, and independently converts the PostgreSQL query results into a CSV file.
6. **Priority branch:** Retrieves flagged businesses from `mart.priority`, appends them to a separate Google Sheets destination, and independently converts the PostgreSQL query results into a CSV file.
7. **Email delivery:** Each branch passes its CSV through a Wait node before sending its own email with the report attachment.

Both reporting branches execute after successful validation. Each has its own Google Sheets destination and email delivery path.

**Important:** The Segment Year report is limited to 500 records per execution. The source dataset is historical, so repeated scheduled executions can append and email the same records again. The current workflow does not implement incremental reporting or duplicate prevention.

## Challenges and how I solved them

Only problems that affected correctness, reliability or delivery are listed.

| Where I got stuck | Root cause | Fix |
| --- | --- | --- |
| Check-in load failed with `CardinalityViolation` | Unnesting produced repeated `(business_id, date)` pairs in one upsert batch | `SELECT DISTINCT` and a composite key. 817,283 raw timestamps reduce to 817,111 pairs |
| Profiler showed zero nulls in `_rescued_data` | The text `null` was stored instead of SQL `NULL` | `NULLIF` cleanup in the ETL, and the profiler reads the core schema |
| Reruns duplicated tips | Tips have no natural key | `TRUNCATE ... RESTART IDENTITY` in the same transaction |
| Failed loads and profiles looked successful | Exceptions were caught and swallowed | The ETL re-raises after rollback. The profiler tracks `failed_tables` and exits with code 1 |
| Materialized views did not appear in Power BI | The Power BI navigator did not list them | Converted the mart to standard views and removed view indexes |
| Star chart would inflate totals | Unpivoting n1 to n5 inside `rating_2021` repeats each business five times | Separate `yearly_star_ratings` view (69,680 rows) |
| `high_confidence_flag` overstated the evidence | A fixed t cutoff with no degrees of freedom or multiple-testing correction | Added `welch_df`, renamed it `strong_decline_signal` and documented it as a heuristic |
| Power BI refresh failed on all 11 tables | A DAX `Status` column collided with SQL `status` (names are case-insensitive) | Removed the Power BI column so the label comes from SQL only |
| Open Rate query raised `boolean = integer` and could hide unknowns | `is_open` is boolean | Cast to `int`, count `NULL` separately, divide by known-status businesses |
| Unclear meaning of `NULL` Elite values | 34,875 of 44,984 reviews had no `elite` value | Audited every row, kept them as `unlisted`, kept `unknown` for missing users |
| Gmail node returned `Forbidden` | No OAuth scope configured | Added the `gmail.send` scope |

## Repository structure

```text
Nashville-Vibe-Analysis/
├── automation/
│   ├── README.md                       n8n design notes
│   ├── n8n_workflow.json               sanitized workflow export
│   ├── diagrams/                       workflow diagram (.mmd, .dot, .svg, .png)
│   └── sql/                            validate_mart_readiness, segment_year_report, priority_q3_q4_report
├── data/                               raw CSVs, git-ignored
├── docs/
│   ├── architecture.md
│   ├── Dashboard.pbix
│   └── img/                            dashboard, data model and workflow screenshots
├── pipeline/
│   ├── transformation.py               raw to core, one transaction
│   └── profile.py                      core-table profiler
├── sql/
│   ├── 01_schemas.sql
│   ├── 02_table_creation.sql           raw tables
│   ├── 03_importing_dataset.sql        server-side COPY alternative (edit paths for your machine)
│   ├── 04_core_schema_table_creation.sql
│   ├── 05_nashville_mart/
│   │   ├── 01_foundations/             00 to 03
│   │   ├── 02_hubs/                    04, 05
│   │   ├── 03_analytics/               06, 07
│   │   └── 04_insights/                08 to 11
│   └── 06_checks/                      01_null_audit.sql
├── tests/
│   ├── test_data_quality.py
│   └── tested.png
├── requirements.txt
├── requirements-dev.txt                runtime packages plus pytest
├── LICENSE
└── README.md
```

## Reproduce the analysis

<details>
<summary>Setup, load, transform, build and test</summary>

You need PostgreSQL 16 with `psql`, Python 3.12 and Git. The source CSVs are not distributed. To rebuild the published totals, use the same five CSVs in the column order defined in [`sql/02_table_creation.sql`](sql/02_table_creation.sql). Other extracts produce different results.

**1. Environment**

```bash
git clone https://github.com/noumanahamed01-pixel/Nashville-Vibe-Analysis.git
cd Nashville-Vibe-Analysis
python -m venv .venv
source .venv/bin/activate          # macOS / Linux
# .venv\Scripts\activate           # Windows
python -m pip install -r requirements.txt
```

Create an empty database named `nashville_vibe` and an untracked `.env` in the repository root:

```dotenv
PGHOST=localhost
PGPORT=5432
PGDATABASE=nashville_vibe
PGUSER=your_role
PGPASSWORD=your_password
```

**2. Load the CSVs once.** Place the five files in `data/raw/`, then start `psql -X -v ON_ERROR_STOP=1 -h localhost -p 5432 -U your_role -d nashville_vibe` from the repository root.

The 12th column of `user_raw.csv` is `compliment_writer`, while the landing table calls it `compliment_writes`. The load is positional, so keep that column in position 12.

```text
\i sql/01_schemas.sql
\i sql/02_table_creation.sql
BEGIN;
\copy raw.business FROM 'data/raw/business_raw.csv' WITH (FORMAT csv, HEADER true)
\copy raw.checkin FROM 'data/raw/checkin_raw.csv' WITH (FORMAT csv, HEADER true)
\copy raw.review FROM 'data/raw/review_raw.csv' WITH (FORMAT csv, HEADER true)
\copy raw.tip FROM 'data/raw/tip_raw.csv' WITH (FORMAT csv, HEADER true)
\copy raw."user" FROM 'data/raw/user_raw.csv' WITH (FORMAT csv, HEADER true)
COMMIT;
\i sql/04_core_schema_table_creation.sql
\q
```

Re-importing into a populated raw schema causes key conflicts. Roll back an open transaction before retrying.

**3. Transform and profile**

```bash
python -m pipeline.transformation
python -m pipeline.profile core
```

The transformation upserts businesses, reviews and check-ins. It replaces tips and users, so use complete input files for those tables.

**4. Build the mart.** Open one `psql` session and run the scripts in this order. `00_init.sql` opens a transaction, so finish with `COMMIT;`.

```text
\i sql/05_nashville_mart/01_foundations/00_init.sql

\i sql/05_nashville_mart/01_foundations/01_v_business.sql
\i sql/05_nashville_mart/01_foundations/02_dim_month.sql
\i sql/05_nashville_mart/01_foundations/03_open_rate_summary.sql

\i sql/05_nashville_mart/02_hubs/04_bridge_business_category.sql
\i sql/05_nashville_mart/02_hubs/05_business_month.sql

\i sql/05_nashville_mart/03_analytics/06_segmentyear.sql
\i sql/05_nashville_mart/03_analytics/07_checkins_hours.sql

\i sql/05_nashville_mart/04_insights/08_priority_drop.sql
\i sql/05_nashville_mart/04_insights/09_rating_bayesian.sql
\i sql/05_nashville_mart/04_insights/10_elite_comparison.sql
\i sql/05_nashville_mart/04_insights/11_yearly_star_rating.sql
COMMIT;
```

Mart objects are views, so a data refresh means re-running the core load. Several scripts use `DROP VIEW ... CASCADE`, which also drops dependent views, so always rebuild in the full order above.

**5. Test**

```bash
pip install -r requirements-dev.txt
pytest -v
```

**6. Dashboard and automation.** Open `docs/Dashboard.pbix` in Power BI Desktop and update its PostgreSQL data source. Import `automation/n8n_workflow.json` into n8n and attach your own credentials.

</details>

## Limitations

- The data describes platform activity in 2020 and 2021. Check-ins give no reliable count of unique visitors.
- Open status comes from a single snapshot, not from the analysis period.
- Only 1.02% of listings (71 of 6,968) met the quarterly volume requirement, so the shortlist says little about most venues.
- `strong_decline_signal` is a screening rule. It is not adjusted for 71 simultaneous comparisons and does not guarantee statistical significance.
- Reviews can suggest a question for an owner. They cannot establish why a rating fell.
- Test totals are specific to the reference extract.
- `docs/Dashboard.pbix` contains imported mart data (business names and coordinates, no review text). Check the source dataset's terms before redistributing it.

## Roadmap

- [x] PostgreSQL mart with a documented grain per object
- [x] Three-page Power BI report
- [x] Scheduled n8n workflow with a validation gate
- [x] Automated data quality checks (`pytest`)
- [x] Idempotency check: run the transformation twice and reconcile row counts for all five core tables
- [ ] Unit tests on synthetic inputs, including a venue with two tags and a month with no reviews
- [ ] CI run of the test suite against a PostgreSQL service container
- [ ] Enable recurring delivery only when a new, complete source batch can be identified

## License

The [MIT license](LICENSE) covers the project code. Source datasets are separate and are not distributed here.

---

**M Numan Ahamed** · [GitHub](https://github.com/noumanahamed01-pixel)
