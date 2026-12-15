-- Nashville Vibe Analysis | PostgreSQL 16 | Historical extract
-- Run after the five core tables are populated. Use a development database.
-- These ordinary views reflect the current committed core tables.
-- The fixed two-year window makes the period comparisons reproducible.
-- Display rounding belongs in the dashboard, after filters and aggregation.

BEGIN;

-- Refresh planner statistics on a freshly loaded database.
ANALYZE core.business;
ANALYZE core.review;
ANALYZE core.checkin;
ANALYZE core.tip;
ANALYZE core.user;

-- These labels are consistent in this extract. Stop if another file needs normalization.
DO $scope$
BEGIN
    IF EXISTS (
        SELECT 1 FROM core.business
        WHERE upper(btrim(city)) = 'NASHVILLE' AND upper(btrim(state)) = 'TN'
          AND (city <> 'Nashville' OR state <> 'TN')
    ) THEN
        RAISE EXCEPTION 'Normalize city and state in core.business before building this mart';
    END IF;
END;
$scope$;

-- 1. One row per business. Profile attributes describe the extract snapshot.
CREATE OR REPLACE VIEW mart.v_business AS
SELECT business_id, name, is_open,
       COALESCE(NULLIF(btrim(postal_code), ''), 'Unknown') AS zip_code,
       latitude, longitude, categories,
       stars AS snapshot_stars, review_count AS snapshot_review_count
FROM core.business
WHERE city = 'Nashville' AND state = 'TN';

-- 2. One row per reporting month. Use [month_start, month_end] throughout.
CREATE OR REPLACE VIEW mart.dim_month AS
SELECT d::date AS month_start, (d + interval '1 month')::date AS month_end,
       extract(year FROM d)::integer AS report_year,
       extract(quarter FROM d)::integer AS quarter_no
FROM generate_series(timestamp '2020-01-01', timestamp '2021-12-01',
                     interval '1 month') AS months(d);

-- 3. One distinct business/tag membership. Preserve untagged businesses.
CREATE OR REPLACE VIEW mart.bridge_business_category AS
SELECT DISTINCT b.business_id, COALESCE(tags.category, 'Uncategorized') AS category
FROM mart.v_business AS b
LEFT JOIN LATERAL (
    SELECT btrim(token) AS category
    FROM unnest(string_to_array(b.categories, ',')) AS parts(token)
    WHERE lower(btrim(token)) NOT IN ('', 'null')
) AS tags ON true;

-- 4. Aggregate each source separately, then combine on BOTH keys.
-- A zero count means no records in this extract for that business-month.
-- The snapshot cannot establish whether a venue operated during the month.
CREATE OR REPLACE VIEW mart.business_month AS
WITH bounds AS (
    SELECT min(month_start) AS start_date, max(month_end) AS end_date
    FROM mart.dim_month
), reviews AS (
    SELECT r.business_id, date_trunc('month', r.date)::date AS month_start,
           count(*) AS review_n, sum(r.stars) AS star_sum,
           count(*) FILTER (WHERE r.stars = 1) AS n1,
           count(*) FILTER (WHERE r.stars = 2) AS n2,
           count(*) FILTER (WHERE r.stars = 3) AS n3,
           count(*) FILTER (WHERE r.stars = 4) AS n4,
           count(*) FILTER (WHERE r.stars = 5) AS n5,
           sum(r.useful) AS useful_n, sum(r.funny) AS funny_n, sum(r.cool) AS cool_n
    FROM core.review AS r CROSS JOIN bounds AS w
    WHERE r.date >= w.start_date AND r.date < w.end_date
      AND r.stars IN (1, 2, 3, 4, 5)
    GROUP BY 1, 2
), checkins AS (
    SELECT c.business_id, date_trunc('month', c.date)::date AS month_start,
           count(*) AS checkin_n
    FROM core.checkin AS c CROSS JOIN bounds AS w
    WHERE c.date >= w.start_date AND c.date < w.end_date
    GROUP BY 1, 2
), tips AS (
    SELECT t.business_id, date_trunc('month', t.date)::date AS month_start,
           count(*) AS tip_n, sum(t.compliment_count) AS compliment_n
    FROM core.tip AS t CROSS JOIN bounds AS w
    WHERE t.date >= w.start_date AND t.date < w.end_date
    GROUP BY 1, 2
)
SELECT b.business_id, m.month_start,
       COALESCE(r.review_n, 0) AS review_n, COALESCE(r.star_sum, 0) AS star_sum,
       COALESCE(r.n1, 0) AS n1, COALESCE(r.n2, 0) AS n2,
       COALESCE(r.n3, 0) AS n3, COALESCE(r.n4, 0) AS n4, COALESCE(r.n5, 0) AS n5,
       COALESCE(r.useful_n, 0) AS useful_n, COALESCE(r.funny_n, 0) AS funny_n,
       COALESCE(r.cool_n, 0) AS cool_n,
       COALESCE(c.checkin_n, 0) AS checkin_n, COALESCE(t.tip_n, 0) AS tip_n,
       COALESCE(t.compliment_n, 0) AS compliment_n
FROM mart.v_business AS b
CROSS JOIN mart.dim_month AS m
LEFT JOIN reviews AS r USING (business_id, month_start)
LEFT JOIN checkins AS c USING (business_id, month_start)
LEFT JOIN tips AS t USING (business_id, month_start);

-- 5. Each row represents one category OR one ZIP in a particular year.
-- Businesses belong to one ZIP and possibly many categories.
-- Never sum across these two breakdowns or add categories to get a city total.
CREATE OR REPLACE VIEW mart.segment_year AS
WITH annual AS (
    SELECT business_id, extract(year FROM month_start)::integer AS report_year,
           sum(review_n) AS review_n, sum(star_sum) AS star_sum, sum(n1 + n2) AS low_n,
           sum(checkin_n) AS checkin_n, sum(tip_n) AS tip_n
    FROM mart.business_month
    GROUP BY 1, 2
), segments AS (
    SELECT business_id, 'ZIP' AS segment_type, zip_code AS segment
    FROM mart.v_business
    UNION ALL
    SELECT business_id, 'Category', category
    FROM mart.bridge_business_category
)
SELECT a.report_year, s.segment_type, s.segment,
       count(*) AS listing_n, count(*) FILTER (WHERE b.is_open) AS open_n,
       count(b.is_open) AS known_status_n,
       count(*) FILTER (WHERE a.review_n > 0) AS reviewed_listing_n,
       sum(a.review_n) AS review_n, sum(a.star_sum) AS star_sum, sum(a.low_n) AS low_n,
       sum(a.star_sum) / NULLIF(sum(a.review_n), 0) AS avg_stars,
       sum(a.checkin_n) AS checkin_n, sum(a.tip_n) AS tip_n
FROM annual AS a
JOIN mart.v_business AS b USING (business_id)
JOIN segments AS s USING (business_id)
GROUP BY 1, 2, 3;

-- 6. Weekday and hour are taken from stored timestamps, whose zone is unverified.
CREATE OR REPLACE VIEW mart.checkin_hour AS
SELECT c.business_id, date_trunc('month', c.date)::date AS month_start,
       extract(isodow FROM c.date)::integer AS iso_day,
       extract(hour FROM c.date)::integer AS hour_no, count(*) AS checkin_n
FROM core.checkin AS c
JOIN mart.v_business AS b USING (business_id)
WHERE c.date >= (SELECT min(month_start) FROM mart.dim_month)
  AND c.date < (SELECT max(month_end) FROM mart.dim_month)
GROUP BY 1, 2, 3, 4;

-- 7. One business per fixed comparison. Keep both counts beside each change.
CREATE OR REPLACE VIEW mart.priority AS
WITH quarters AS (
    SELECT business_id,
           sum(review_n) FILTER (WHERE month_start < DATE '2021-10-01') AS prior_n,
           sum(review_n) FILTER (WHERE month_start >= DATE '2021-10-01') AS recent_n,
           sum(star_sum) FILTER (WHERE month_start < DATE '2021-10-01') AS prior_sum,
           sum(star_sum) FILTER (WHERE month_start >= DATE '2021-10-01') AS recent_sum,
           sum(n1 + n2) FILTER (WHERE month_start < DATE '2021-10-01') AS prior_low,
           sum(n1 + n2) FILTER (WHERE month_start >= DATE '2021-10-01') AS recent_low
    FROM mart.business_month
    WHERE month_start >= DATE '2021-07-01' AND month_start < DATE '2022-01-01'
    GROUP BY business_id
), rates AS (
    SELECT business_id, prior_n, recent_n,
           prior_sum / NULLIF(prior_n, 0) AS prior_mean,
           recent_sum / NULLIF(recent_n, 0) AS recent_mean,
           100.0 * (recent_low / NULLIF(recent_n, 0)
                    - prior_low / NULLIF(prior_n, 0)) AS low_change_pp,
           prior_n >= 20 AND recent_n >= 20 AS eligible,
           2 * (recent_sum * prior_n - prior_sum * recent_n)
               <= -prior_n * recent_n AS drop_at_least_half
    FROM quarters
)
SELECT business_id, prior_n, recent_n, prior_mean, recent_mean,
       recent_mean - prior_mean AS delta_stars, low_change_pp,
       eligible, eligible AND drop_at_least_half AS flagged
FROM rates;

-- 8. Optional 2021 ranking with a city prior worth 20 reviews.
CREATE OR REPLACE VIEW mart.rating_2021 AS
WITH totals AS (
    SELECT business_id, sum(star_sum) AS star_sum, sum(review_n) AS review_n
    FROM mart.business_month
    WHERE month_start >= DATE '2021-01-01' AND month_start < DATE '2022-01-01'
    GROUP BY 1 HAVING sum(review_n) > 0
), scores AS (
    SELECT *, sum(star_sum) OVER () / NULLIF(sum(review_n) OVER (), 0) AS city_mean
    FROM totals
)
SELECT business_id, review_n, star_sum / review_n AS raw_mean, city_mean,
       (star_sum + 20 * city_mean) / (review_n + 20) AS adjusted_mean
FROM scores;

-- 9. Optional same-venue 2021 contrast. An unmatched profile stays unknown.
-- The token '20,20' in the file is ambiguous for 2020. Do not infer that award.
CREATE OR REPLACE VIEW mart.elite_2021 AS
WITH labeled AS (
    SELECT r.business_id, r.stars,
           CASE WHEN u.user_id IS NULL THEN 'unknown'
                WHEN '2021' = ANY(string_to_array(replace(u.elite, ' ', ''), ','))
                     THEN 'listed'
                ELSE 'unlisted' END AS status
    FROM core.review AS r
    JOIN mart.v_business AS b USING (business_id)
    LEFT JOIN core."user" AS u USING (user_id)
    WHERE r.date >= DATE '2021-01-01' AND r.date < DATE '2022-01-01'
      AND r.stars IN (1, 2, 3, 4, 5)
), by_venue AS (
    SELECT business_id, count(*) FILTER (WHERE status = 'listed') AS listed_n,
           count(*) FILTER (WHERE status = 'unlisted') AS unlisted_n,
           count(*) FILTER (WHERE status = 'unknown') AS unknown_n,
           avg(stars) FILTER (WHERE status = 'listed') AS listed_mean,
           avg(stars) FILTER (WHERE status = 'unlisted') AS unlisted_mean
    FROM labeled
    GROUP BY 1
)
SELECT *, CASE WHEN listed_n >= 10 AND unlisted_n >= 10
               THEN listed_mean - unlisted_mean END AS gap_stars
FROM by_venue;

COMMIT;

-- Run these read-only checks against the same core snapshot.
-- The first query reports both the number of rows and the distinct key count.
SELECT count(*) AS rows_seen,
       count(DISTINCT (business_id, month_start)) AS distinct_keys,
       count(*) FILTER (WHERE review_n <> n1 + n2 + n3 + n4 + n5) AS bad_buckets,
       count(*) FILTER (WHERE star_sum <> n1 + 2*n2 + 3*n3 + 4*n4 + 5*n5) AS bad_sums
FROM mart.business_month;

-- Reconcile the dashboard year to the three independently scoped sources.
WITH actual AS (
    SELECT sum(review_n) AS reviews, sum(checkin_n) AS checkins, sum(tip_n) AS tips
    FROM mart.business_month
    WHERE month_start >= DATE '2021-01-01' AND month_start < DATE '2022-01-01'
)
SELECT reviews - (SELECT count(*) FROM core.review r JOIN mart.v_business b USING (business_id)
                  WHERE r.date >= DATE '2021-01-01' AND r.date < DATE '2022-01-01'
                    AND r.stars IN (1,2,3,4,5)) AS review_difference,
       checkins - (SELECT count(*) FROM core.checkin c JOIN mart.v_business b USING (business_id)
                   WHERE c.date >= DATE '2021-01-01' AND c.date < DATE '2022-01-01') AS checkin_difference,
       tips - (SELECT count(*) FROM core.tip t JOIN mart.v_business b USING (business_id)
               WHERE t.date >= DATE '2021-01-01' AND t.date < DATE '2022-01-01') AS tip_difference
FROM actual;

SELECT count(*) FILTER (WHERE eligible) AS eligible_n,
       count(*) FILTER (WHERE flagged) AS flagged_n
FROM mart.priority;

-- 4th check | Count unusable review dates and stars before trusting the review filter.
SELECT count(*) AS malformed
FROM core.review r JOIN mart.v_business b USING (business_id)
WHERE r.date IS NULL OR r.stars IS NULL OR r.stars NOT IN (1,2,3,4,5);

-- 5th check | Investigate repeated tip content, excluding regenerated tip_id. Do not auto-delete.
WITH duplicates AS (
    SELECT t.business_id, t.user_id, t.date, t.text, t.compliment_count, count(*) AS copies
    FROM core.tip t JOIN mart.v_business b USING (business_id)
    GROUP BY 1, 2, 3, 4, 5 HAVING count(*) > 1
)
SELECT count(*) AS repeat_groups, sum(copies - 1) AS extra_rows,
       count(*) FILTER (WHERE date >= DATE '2020-01-01' AND date < DATE '2022-01-01') AS in_window
FROM duplicates;

-- 6th check | ZIP totals, including Unknown, must match city totals for each year.
select report_year, sum(listing_n) as n, sum(review_n) as reviews, sum(checkin_n) as checks,sum(tip_n) as tips from mart.segment_year where segment_type='ZIP' group by 1 order by 1;

-- Example A | 24 months. Compute lag before filtering the output to one year.
WITH monthly AS (
    SELECT month_start, sum(review_n) AS reviews, sum(checkin_n) AS checkins,
           sum(tip_n) AS tips, sum(star_sum) / NULLIF(sum(review_n), 0) AS stars,
           100.0 * sum(n1 + n2) / NULLIF(sum(review_n), 0) AS low_pct
    FROM mart.business_month
    GROUP BY month_start
), lagged AS (
    SELECT *, lag(reviews) OVER w AS r1, lag(reviews, 12) OVER w AS r12,
           lag(checkins) OVER w AS c1, lag(checkins, 12) OVER w AS c12
    FROM monthly WINDOW w AS (ORDER BY month_start)
)
SELECT month_start, reviews, checkins, tips, round(stars, 3) AS stars, round(low_pct, 2) AS low_pct,
       round(100.0 * (reviews - r1) / NULLIF(r1, 0), 2) AS review_mom_pct,
       round(100.0 * (reviews - r12) / NULLIF(r12, 0), 2) AS review_yoy_pct,
       round(100.0 * (checkins - c1) / NULLIF(c1, 0), 2) AS checkin_mom_pct,
       round(100.0 * (checkins - c12) / NULLIF(c12, 0), 2) AS checkin_yoy_pct
FROM lagged ORDER BY month_start;

-- Example B | Category ranking. Demonstration threshold of 50 reviewed businesses.
SELECT segment,listing_n,reviewed_listing_n,review_n, round(avg_stars,3) AS stars,checkin_n
FROM mart.segment_year
WHERE report_year = 2021 AND segment_type = 'Category' AND reviewed_listing_n >= 50
ORDER BY avg_stars DESC, review_n DESC, segment LIMIT 5;

-- Example C | Compare within-business rating changes by the direction of check-in change.
WITH visits AS (
    SELECT business_id,
           sum(checkin_n) FILTER (WHERE month_start < DATE '2021-10-01') AS q3,
           sum(checkin_n) FILTER (WHERE month_start >= DATE '2021-10-01') AS q4
    FROM mart.business_month
    WHERE month_start >= DATE '2021-07-01' AND month_start < DATE '2022-01-01'
    GROUP BY business_id
)
SELECT CASE WHEN q4 > q3 THEN 'up' WHEN q4 < q3 THEN 'down' ELSE 'unchanged' END AS checkins,
       count(*) AS businesses, sum(q3) AS q3_checkins, sum(q4) AS q4_checkins,
       round(avg(delta_stars), 3) AS mean_star_change,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY delta_stars)::numeric, 3) AS median_change,
       count(*) FILTER (WHERE flagged) AS flags
FROM visits JOIN mart.priority USING (business_id)
WHERE eligible
GROUP BY 1 ORDER BY 1;

-- Example D | Three largest declines. Use the full precision for ordering.
SELECT business_id, prior_n, recent_n, round(prior_mean, 3) AS prior_mean,
       round(recent_mean, 3) AS recent_mean, round(delta_stars, 3) AS change,
       round(low_change_pp, 2) AS low_change_pp
FROM mart.priority WHERE flagged
ORDER BY delta_stars, recent_n DESC, business_id LIMIT 3;

-- Example E | Sensitivity of the shortlist to the review minimum in each quarter.
SELECT floor_n, count(*) FILTER (WHERE least(prior_n, recent_n) >= floor_n) AS eligible_n,
       count(*) FILTER (WHERE least(prior_n, recent_n) >= floor_n AND delta_stars <= -0.50) AS flagged_n
FROM mart.priority CROSS JOIN (VALUES (10), (20), (30)) AS cutoffs(floor_n)
GROUP BY floor_n ORDER BY floor_n;

-- Example F | Compare flagged restaurants with other eligible restaurants. Each peer has one vote.
WITH restaurants AS (
    SELECT p.*, b.zip_code
    FROM mart.priority p JOIN mart.v_business b USING (business_id)
    WHERE p.eligible AND EXISTS (
        SELECT 1 FROM mart.bridge_business_category bc
        WHERE bc.business_id = p.business_id AND bc.category = 'Restaurants'
    )
), pool AS (
    SELECT a.business_id, a.delta_stars, a.recent_n,
           count(b.business_id) FILTER (WHERE b.zip_code = a.zip_code AND a.zip_code <> 'Unknown') AS local_n,
           avg(b.delta_stars) FILTER (WHERE b.zip_code = a.zip_code AND a.zip_code <> 'Unknown') AS local_mean,
           count(b.business_id) AS city_n, avg(b.delta_stars) AS city_mean
    FROM restaurants a LEFT JOIN restaurants b ON a.business_id <> b.business_id
    WHERE a.flagged
    GROUP BY 1, 2, 3
)
SELECT row_number() OVER (ORDER BY delta_stars, recent_n DESC, business_id) AS queue_position,
       round(delta_stars, 3) AS own_change, local_n,
       CASE WHEN local_n >= 5 THEN 'Same ZIP' WHEN city_n >= 5 THEN 'All TN Nashville ZIPs'
            ELSE 'Insufficient peers' END AS peer_scope,
       CASE WHEN local_n >= 5 THEN local_n ELSE city_n END AS peer_n,
       round(CASE WHEN local_n >= 5 THEN local_mean WHEN city_n >= 5 THEN city_mean END, 3) AS peer_change
FROM pool ORDER BY queue_position;
