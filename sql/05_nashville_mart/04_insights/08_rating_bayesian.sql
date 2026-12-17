-- 8. Bayesian Weighted 2021 Rating View (m = 20 prior)
CREATE OR REPLACE VIEW mart.rating_2021 AS
WITH totals AS (
    SELECT business_id, sum(stars_n) AS star_sum, sum(review_n) AS review_n
    FROM mart.business_month
    WHERE month_start >= DATE '2021-01-01' AND month_start < DATE '2022-01-01'
    GROUP BY 1 HAVING sum(review_n) > 0
), scores AS (
    SELECT *, (sum(star_sum) OVER ())::numeric / NULLIF(sum(review_n) OVER (), 0) AS city_mean
    FROM totals
)
SELECT business_id, review_n, star_sum::numeric / review_n AS raw_mean, city_mean,
       (star_sum + 20 * city_mean) / (review_n + 20) AS adjusted_mean
FROM scores;