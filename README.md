# Nashville Vibe Analysis

![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-336791?logo=postgresql&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)
![Power BI](https://img.shields.io/badge/Power%20BI-Dashboard-F2C811?logo=powerbi&logoColor=black)
![n8n](https://img.shields.io/badge/n8n-Automation-EA4B71)
![License](https://img.shields.io/badge/License-MIT-green)

**Which Nashville businesses should a local association contact first about a drop in customer ratings?**

This project turns five Yelp-style CSV extracts into a PostgreSQL reporting mart, a three-page Power BI dashboard and an n8n alert workflow. In a scenario with time for three owner calls, **71 of 6,968 listings** had enough reviews to compare Q3 and Q4 2021. **Four** met the decline threshold, and **one** (Ruby Sunshine) also passed the stricter high-confidence screen.

[Dashboard](#the-dashboard) · [The first three calls](#the-first-three-calls) · [Architecture](#architecture) · [Data model](#data-model) · [Engineering decisions](#engineering-decisions) · [n8n automation](#n8n-automation) · [Reproduce](#reproduce-the-analysis) · [Limitations](#limitations)

## At a glance

| | |
| --- | --- |
| **Scope** | 6,968 Nashville, TN listings, January 2020 to December 2021 |
| **Activity** | 79,692 reviews, 58,949 check-ins, 3,583 tips |
| **Source data** | 6,971 businesses, 817,111 check-ins, 451,571 reviews, 52,503 tips and 180,431 users in the core schema |
| **Stack** | PostgreSQL 16, Python 3.12 (psycopg2, pandas), SQL views, Power BI (DAX), n8n |
| **Output** | A three-owner call list, a Power BI report and an automated shortlist email |

## The dashboard

### 1. Market Overview
How big is the market and how did activity move over two years? KPI cards, business density map, monthly reviews against check-ins, and the star distribution.

![Market Overview page](docs/img/01_market_overview.png)

### 2. Customer Engagement
When do people check in, and how do ratings behave? A weekday by hour check-in heatmap, review volume against rating, Bayesian-adjusted rankings, and the monthly share of one- and two-star reviews.

![Customer Engagement page](docs/img/02_customer_engagement.png)

### 3. Business Risk and Actions
The decision page. A flagged shortlist from `mart.priority` with Q3 and Q4 means, the change, a Welch t-statistic and a status, plus a monthly trend for the selected venue.

![Business Risk and Actions page](docs/img/03_business_risk_actions.png)

## The first three calls

The [priority view](sql/05_nashville_mart/04_insights/07_priority_drop.sql) requires at least 20 reviews in **each** quarter and a decline of at least 0.50 stars. It calculates the change as Q4 mean minus Q3 mean. The three-call limit is a scenario assumption.

| Venue | ZIP | Reviews, Q3 / Q4 | Q3 stars | Q4 stars | Change |
| --- | --- | ---: | ---: | ---: | ---: |
| Ruby Sunshine | 37212 | 25 / 21 | 3.880 | 2.952 | −0.928 |
| Butcher & Bee | 37206 | 20 / 20 | 4.550 | 3.700 | −0.850 |
| Frothy Monkey | 37219 | 31 / 25 | 3.419 | 2.720 | −0.699 |

At Ruby Sunshine, one- and two-star reviews rose from 5 of 25 to 9 of 21. Seven Q4 reviews mentioned the waitlist, including three low ratings. **How did guests who joined online know whether to check in again on arrival?** That is a useful question for the owner. The reviews alone cannot establish the cause.

```sql
SELECT b.business_name, b.zip_code, p.prior_n, p.recent_n,
       round(p.prior_mean, 3) AS q3_stars,
       round(p.recent_mean, 3) AS q4_stars,
       round(p.delta_stars, 3) AS change_stars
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

Review volume grew 29.6% while 58 fewer listings received a review. A useful next step is to compare the same venues in both years to separate changes in the mix of businesses from changes within each venue.

## Architecture

```mermaid
flowchart TD
    A["Five CSV extracts"] --> B["raw schema"]
    B -->|"Python runs SQL"| C["core schema"]
    C --> D["mart views"]
    D --> E["Power BI report"]
    D -->|"mart.priority"| F["n8n workflow"]
    F --> G["Google Sheet and CSV"]
    F --> H["Gmail alert"]
```

| Layer | What happens |
| --- | --- |
| **raw** | Five CSVs land as loaded. Nothing is cleaned. |
| **core** | [`pipeline/transformation.py`](pipeline/transformation.py) runs the loads in one transaction with explicit type casts, whitespace and empty-string cleanup, and upserts. The check-in parser expands 6,178 timestamp lists into 817,111 distinct business and timestamp pairs. |
| **mart** | SQL views for Nashville, TN only, with a 24-month calendar. Reviews, tips and check-ins are aggregated separately before they join the business-month grid. |
| **report** | Power BI reads the mart. The n8n workflow reads `mart.priority`. |

[`pipeline/profile.py`](pipeline/profile.py) reads the core schema directly and reports column counts, null percentages and duplicate rows for all five tables. The final run found zero duplicates in every table...
['NOTE]
For a detailed architecture breakdown, see ['docs/architecture.md'](docs/architecture.md).
## Data model

![Power BI data model](docs/img/power_bi_data_model.png)

Every mart object has one stated grain. This matters because Power BI sums whatever rows it is given.

| Object | One row per | Used for |
| --- | --- | --- |
| `mart.v_business` | Business (6,968) | Names, ZIP, location, open status |
| `mart.dim_month` | Month (24) | Calendar from Jan 2020 to Dec 2021 |
| `mart.business_month` | Business and month (167,232) | Reviews, star counts n1 to n5, check-ins, tips |
| `mart.bridge_business_category` | Business and category tag | Category analysis |
| `mart.segment_year` | Year, segment and business | ZIP and category annual summaries |
| `mart.checkin_hour` | Business, month, weekday and hour | Check-in heatmap |
| `mart.priority` | Business (6,968) | Q3 to Q4 decline screen |
| `mart.rating_2021` | Business with 2021 reviews | Bayesian-adjusted ranking |
| `mart.elite_2021` | Business | Elite and regular reviewer contrast |
| `mart.open_rate_summary` | Whole market (1) | Open Rate KPI card |
| `mart.yearly_star_ratings` | Business, year and star (69,680) | Star distribution chart only |

**Grain rule.** Never compute an average or Open Rate from `mart.yearly_star_ratings`. It repeats each business ten times (6,968 × 2 years × 5 stars).

## Analytical methods

- **Decline screen.** Quarterly means come from sums and sums of squares over `mart.business_month`, so the Welch t-statistic is computed in SQL without scanning review rows. A venue is flagged at a drop of at least 0.50 stars with 20 or more reviews in each quarter. `high_confidence_flag` adds `welch_t <= -1.96`.
- **Small-sample adjustment.** [`rating_2021`](sql/05_nashville_mart/04_insights/08_rating_bayesian.sql) shrinks each venue toward the city mean: `(star_sum + 20 × city_mean) / (review_n + 20)`. A 4.9 on a handful of reviews no longer outranks a 4.6 on hundreds.
- **Elite contrast.** Reviews are labelled by whether the reviewer's Elite list includes 2021. Elite-listed reviewers wrote about 20.7% of 2021 reviews with a known reviewer status.
- **Counting rule.** A venue can have several category tags. For the combined Bars or Restaurants group, a direct join counts 48,112 reviews in 2021. Selecting venues with `EXISTS` counts 33,884. The difference comes from 585 listings with both tags.

## Power BI measures

Measures sit on top of the mart so the report never re-derives a business rule.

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

Status =
IF('mart priority'[high_confidence_flag] = TRUE(), "High Conf",
   IF('mart priority'[flagged] = TRUE(), "Flagged", "Normal"))

Investigation_Subtitle =
"Immediate action items for " & SELECTEDVALUE('mart v_business'[Business], "selected business")
```

Supporting columns on `mart business_month`: `month_num` (`MONTH(month_start)`), `year` (`month_start.[Year]`) and `n1&n2_rating` (`n1 + n2`).

## Engineering decisions

The problems below changed how the pipeline or the model works. Each one would have produced wrong numbers or a fragile rebuild if left alone.

| Problem | Root cause | Fix | Why it matters |
| --- | --- | --- | --- |
| Check-in load failed with `CardinalityViolation` | Unnesting `raw.checkin` produced repeated `(business_id, date)` pairs in one batch, and `ON CONFLICT DO UPDATE` cannot touch a row twice | `SELECT DISTINCT` before insert, and a composite key `(business_id, date)` | 817,283 raw timestamps reduce to 817,111 distinct pairs. 172 same-second repeats are now handled by a stated rule. |
| Profiler reported zero nulls in `_rescued_data` | The load stored the four-character text `null` instead of SQL `NULL` | `NULLIF(NULLIF(TRIM(col), ''), 'null')`, and the profiler now reads the core schema | A data-quality check is only as honest as the values it reads. |
| Re-running the pipeline duplicated tips | Tips have no natural key, so a surrogate `SERIAL` key let every run append | `TRUNCATE ... RESTART IDENTITY` inside the same transaction | The load is safe to repeat. |
| Failed loads looked successful | The `except` block rolled back but swallowed the error | Roll back, then `raise` | The script exits non-zero, so a scheduler or CI job sees the failure. |
| Star chart would inflate every total | Unpivoting n1 to n5 inside `rating_2021` repeats each business five times, which distorts sums, Open Rate and averages | Leave `rating_2021` at one row per business. Add `mart.yearly_star_ratings`, built with `CROSS JOIN LATERAL (VALUES ...)` so `business_month` is scanned once | Row count checks out: 6,968 × 2 × 5 = 69,680. |
| Gmail node returned `Forbidden` | The OAuth consent screen had no scopes configured | Add `https://www.googleapis.com/auth/gmail.send` under Data access in Google Auth Platform | Reconnecting the account does not fix a missing scope. |

## n8n automation

![n8n workflow](docs/img/n8n_workflow.png)

The workflow reads the priority shortlist from PostgreSQL, checks the result, and only then writes and sends it.

1. **Schedule Trigger** starts the run.
2. **Execute a SQL query** reads the shortlist from `mart.priority`.
3. **Execute a SQL query1** runs a second query for validation. <!-- CONFIRM: describe exactly what this second query checks -->
4. **If** routes the run. A failed check goes to **Stop and Error**, so nothing is sent.
5. A passing run appends rows to a Google Sheet, converts the shortlist to a CSV file, waits, then sends the email through Gmail.

The source is a historical extract, so the schedule demonstrates the pattern. It does not imply live data.

## Repository structure

```text
Nashville-Vibe-Analysis/
├── data/                      raw CSVs, git-ignored
├── docs/
│   ├── architecture.md
│   └── images/                dashboard, data model and workflow screenshots
├── pipeline/
│   ├── transformation.py      raw to core, one transaction
│   └── profile.py             row, null and duplicate profile of core
├── sql/
│   ├── 01_schemas.sql
│   ├── 02_table_creation.sql  raw tables
│   ├── 03_importing_dataset.sql
│   ├── 04_core_schema_table_creation.sql
│   └── 05_nashville_mart/
│       ├── 01_foundations/    scope, calendar
│       ├── 02_hubs/           category bridge, business-month grid
│       ├── 03_analytics/      segments, hourly check-ins
│       ├── 04_insights/       priority, Bayesian rating, Elite contrast
│       └── 05_reporting/      Open Rate and star distribution for Power BI
├── LICENSE
└── requirements.txt
```

## Reproduce the analysis

<details>
<summary>Setup, load, transform and build steps</summary>

Use a fresh local database, PostgreSQL 16 with `psql`, Python 3.12 and Git. The source files are excluded from version control. To rebuild the published totals, use the same five CSVs in the column order defined in the [raw tables](sql/02_table_creation.sql). Other extracts can produce different results.

**1. Prepare the workspace** (Windows PowerShell)

```powershell
git clone https://github.com/noumanahamed01-pixel/Nashville-Vibe-Analysis.git
Set-Location Nashville-Vibe-Analysis
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install python-dotenv pandas psycopg2-binary
```

Create an empty database named `nashville_vibe` and an untracked `.env` in the repository root.

```dotenv
PGHOST=localhost
PGPORT=5432
PGDATABASE=nashville_vibe
PGUSER=your_role
PGPASSWORD=
```

**2. Load the five CSVs once.** Place them in `data/raw/`, then open `psql -X -v ON_ERROR_STOP=1 -h localhost -p 5432 -U your_role -d nashville_vibe` from the repository root.

The 12th column of `user_raw.csv` is `compliment_writer`. The landing table calls it `compliment_writes`. The load is positional, so keep that column in position 12.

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

**3. Transform and profile**

```powershell
.\.venv\Scripts\python.exe -m pipeline.transformation
.\.venv\Scripts\python.exe -m pipeline.profile core
```

The transformation upserts businesses, reviews and check-ins. It replaces tips and users, so use complete input files for those tables.

**4. Build the mart** in one `psql` session, in this order:

```text
\i sql/05_nashville_mart/01_foundations/00_init.sql
\i sql/05_nashville_mart/01_foundations/01_v_business.sql
\i sql/05_nashville_mart/01_foundations/02_dim_month.sql
\i sql/05_nashville_mart/02_hubs/03_bridge_business_category.sql
\i sql/05_nashville_mart/02_hubs/04_business_month.sql
\i sql/05_nashville_mart/03_analytics/05_segmentyear.sql
\i sql/05_nashville_mart/03_analytics/06_checkins_hours.sql
\i sql/05_nashville_mart/04_insights/07_priority_drop.sql
\i sql/05_nashville_mart/04_insights/08_rating_bayesian.sql
\i sql/05_nashville_mart/04_insights/09_elite_comparison.sql
\i sql/05_nashville_mart/05_reporting/10_open_rate_summary.sql
\i sql/05_nashville_mart/05_reporting/11_yearly_star_ratings.sql
```

Mart objects are views, so a data refresh means re-running the core load. Several build scripts use `DROP VIEW ... CASCADE`, so inspect downstream dependencies before rebuilding an existing mart.

</details>

## Validation

The five core tables contained 6,971 businesses, 817,111 check-ins, 451,571 reviews, 52,503 tips and 180,431 users. The mart restricts the geography and dates.

```sql
SELECT count(*) AS rows_in_mart,
       count(DISTINCT (business_id, month_start)) AS distinct_keys,
       sum(review_n) AS reviews, sum(checkin_n) AS checkins, sum(tip_n) AS tips
FROM mart.business_month;

SELECT count(*) AS listings,
       count(*) FILTER (WHERE eligible) AS eligible,
       count(*) FILTER (WHERE flagged) AS flagged
FROM mart.priority;
```

| Check | Expected result |
| --- | --- |
| Monthly grid | 167,232 rows and 167,232 distinct keys, from 6,968 listings × 24 months |
| Scoped activity | 79,692 reviews, 58,949 check-ins and 3,583 tips |
| Priority screen | 6,968 listings, 71 eligible, 4 flagged |
| Star distribution view | 69,680 rows |

A count check can miss a corrected rating. For a spot check, Ruby Sunshine in ZIP 37212 had 97 stars across 25 reviews in Q3 and 62 across 21 in Q4. Dividing each star total by its review count reproduces the 0.928-star decline. The dashboard KPI cards (6,968 businesses, 79,692 reviews, 58,949 check-ins, 3,583 tips) match these totals.

## Limitations

- The data describes platform activity during 2020 and 2021. Check-ins give no reliable count of unique visitors.
- Open Rate uses listing status from a single snapshot, not status during the analysis period.
- Only 1.02% of listings (71 of 6,968) met the quarterly volume requirement, so the shortlist says little about most venues.
- `high_confidence_flag` is a screening rule. It does not correct for testing 71 venues, so it does not guarantee statistical significance.
- Reviews can suggest a question for an owner. They cannot establish why a rating fell.

## Roadmap

- [x] PostgreSQL mart with documented grain per object
- [x] Three-page Power BI report
- [x] n8n workflow that validates and delivers the shortlist
- [ ] Repeatable test with synthetic inputs, including a venue with two tags and a month with no reviews
- [ ] Idempotency check: run the transformation twice and reconcile row counts for all five core tables
- [ ] Enable scheduled reporting only when a new, complete source batch can be identified

## License

The [MIT license](LICENSE) covers the project code. Source datasets are separate and are not distributed here.

---

**M Numan Ahamed** · [GitHub](https://github.com/noumanahamed01-pixel)
<!-- Add LinkedIn and email here -->
