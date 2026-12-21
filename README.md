# Nashville Vibe Analysis

**Which Nashville businesses should a local association contact first about a drop in customer ratings?**

This PostgreSQL and Python project turns five historical, Yelp-style CSV extracts into a two-year reporting mart for Nashville, Tennessee. In a scenario with time for three owner calls, **71 of 6,968 listings** had enough reviews to compare Q3 and Q4 2021. Four met the decline threshold.

[Decision SQL](sql/05_nashville_mart/04_insights/07_priority_drop.sql) · [Monthly data model](sql/05_nashville_mart/02_hubs/04_business_month.sql) · [Reproduce the analysis](#reproduce-the-analysis) · [Validation](#validation)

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

## What changed across the city?

| Metric | 2020 | 2021 |
| --- | ---: | ---: |
| Reviews | 34,708 | 44,984 |
| Mean stars per review | 3.914 | 3.798 |
| One- and two-star share | 21.32% | 24.30% |
| Recorded check-ins | 26,730 | 32,219 |
| Listings with reviews | 4,164 | 4,106 |

Review volume grew 29.6% while 58 fewer listings received a review. A useful next step is to compare the same venues in both years to separate changes in the mix of businesses from changes within each venue.

These figures describe platform activity during 2020–2021. Check-ins give no reliable count of unique visitors. Listing status comes from a snapshot. Only 1.02% of listings met the quarterly volume requirement, so the shortlist says little about most venues. The extra statistic in `high_confidence_flag` serves as a screening rule. It does not guarantee statistical significance.

## How the data moves

```mermaid
flowchart TD
    A["Five CSV extracts"] --> B["raw tables"]
    B -->|Python runs SQL| C["core tables"]
    C --> D["Business scope and calendar"]
    D --> E["Category bridge"]
    D --> F["Business by month"]
    C -->|Reviews, check-ins and tips| F
    E --> G["Annual segments"]
    F --> G
    F --> H["Priority and adjusted ratings"]
    C --> I["Hourly check-ins and Elite comparison"]
```

The [Python transformation](pipeline/transformation.py) runs five core loads in one transaction. The check-in parser expands 6,178 timestamp lists into 817,111 distinct business and timestamp pairs. The [profiler](pipeline/profile.py) reports row counts, nulls and duplicate rows for each core table.

| Mart phase | Purpose |
| --- | --- |
| [01 Foundations](sql/05_nashville_mart/01_foundations) | Select Nashville, TN and generate 24 calendar months. This excludes three same-name listings in other states. |
| [02 Hubs](sql/05_nashville_mart/02_hubs) | Split category tags and aggregate reviews, tips and check-ins separately before joining them to the business-month grid. |
| [03 Analytics](sql/05_nashville_mart/03_analytics) | Compare ZIP codes and categories by year. Group observed check-ins by venue, month, weekday and hour. |
| [04 Insights](sql/05_nashville_mart/04_insights) | Screen rating changes, adjust small samples toward the city mean and compare reviewers by 2021 Elite membership. |

**Counting rule.** A venue can have several category tags. For the combined Bars or Restaurants group, a direct join counts 48,112 reviews in 2021. Selecting venues with `EXISTS` counts 33,884. The difference comes from 585 listings with both tags.

## Reproduce the analysis

Use a fresh local database, PostgreSQL 16 with `psql`, Python 3.12 and Git. The source files are excluded from version control. To rebuild the published totals, use the same five CSVs in the column order defined in the [raw tables](sql/02_table_creation.sql). Other extracts can produce different results.

### 1. Prepare the workspace

The following commands use Windows PowerShell. Skip the first two lines if the repository is already open locally.

```powershell
git clone https://github.com/noumanahamed01-pixel/Nashville-Vibe-Analysis.git
Set-Location Nashville-Vibe-Analysis
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install python-dotenv pandas psycopg2-binary
```

This local example uses the prebuilt PostgreSQL driver. The repository also contains a [dependency snapshot](requirement.txt). Use a single installation of the driver in the virtual environment.

Create an empty database named `nashville_vibe` and use a local role that can create schemas. Create an untracked `.env` in the repository root. Replace the example role and supply its password locally.

```dotenv
PGHOST=localhost
PGPORT=5432
PGDATABASE=nashville_vibe
PGUSER=your_role
PGPASSWORD=
```

### 2. Load the five CSVs once

Place the CSVs in `data/raw/`. From the repository root, run `psql -X -v ON_ERROR_STOP=1 -h localhost -p 5432 -U your_role -d nashville_vibe` with the same role. The Python scripts read `.env` separately.

**Header detail.** The 12th column of `user_raw.csv` is `compliment_writer`. The landing table calls it `compliment_writes`. The commands below skip the header and load fields by position. Keep this column in position 12, or explicitly map its name in a header-based loader.

Paste the following into **psql**. These client-side commands replace the machine-specific paths in [the server-side import script](sql/03_importing_dataset.sql). Choose only one import method.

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

Stop on an error. Roll back an open transaction before retrying. Reimporting a populated raw schema can cause key conflicts and duplicate tips.

### 3. Transform and profile

```powershell
.\.venv\Scripts\python.exe -m pipeline.transformation
.\.venv\Scripts\python.exe -m pipeline.profile core
```

Confirm the transformation committed and the profile includes all five tables. The transformation upserts businesses, reviews and check-ins. It replaces tips and users, so use complete input files for those tables. Source deletions in upserted tables need separate handling.

### 4. Build the mart in one connection

Reopen `psql` with the same command from step 2. Run these scripts in order. File 00 starts the transaction and file 09 commits it.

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
```

**Before rebuilding an existing mart**, inspect downstream dependencies. Several build scripts use `DROP MATERIALIZED VIEW ... CASCADE`. For a data-only update with unchanged definitions, refresh `bridge_business_category`, `business_month`, `checkin_hour` and `elite_2021` in the `mart` schema after a successful core load.

## Validation

The reference extract produced the same mart counts across two PostgreSQL builds. The five core tables contained 6,971 businesses, 817,111 check-ins, 451,571 reviews, 52,503 tips and 180,431 users. The mart restricts the geography and dates.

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

A count check can miss a corrected rating. For a spot check, Ruby Sunshine in ZIP 37212 had 97 stars across 25 reviews in Q3 and 62 across 21 in Q4. Dividing each star total by its review count reproduces the 0.928-star decline.

## Roadmap

- [ ] Add a repeatable test using synthetic inputs, including a venue with two tags and a month with no reviews.
- [ ] Publish a two-page Power BI report covering market activity and owner follow-up.
- [ ] Test an on-demand n8n workflow that reconciles the shortlist against core reviews, updates a dedicated Sheet and exports a PDF through Google Drive. Block failed checks and duplicate sends.
- [ ] Enable scheduled reporting only when a new, complete source batch can be identified.

## License

The [MIT license](LICENSE) covers the project code. Source datasets are separate and are not distributed here.

**M Numan Ahamed** · [GitHub](https://github.com/noumanahamed01-pixel)
