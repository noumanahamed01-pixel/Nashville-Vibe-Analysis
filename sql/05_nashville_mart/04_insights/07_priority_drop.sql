-- 7. Priority Shortlist View (with zero-count guard & exact Welch t-statistic)
CREATE OR REPLACE VIEW mart.priority AS
WITH quarters AS (
    SELECT business_id,
           sum(review_n) FILTER (WHERE month_start < DATE '2021-10-01') AS prior_n,
           sum(review_n) FILTER (WHERE month_start >= DATE '2021-10-01') AS recent_n,
           sum(stars_n) FILTER (WHERE month_start < DATE '2021-10-01') AS prior_sum,
           sum(stars_n) FILTER (WHERE month_start >= DATE '2021-10-01') AS recent_sum,
           sum(n1 + 4*n2 + 9*n3 + 16*n4 + 25*n5) FILTER (WHERE month_start < DATE '2021-10-01') AS prior_sq,
           sum(n1 + 4*n2 + 9*n3 + 16*n4 + 25*n5) FILTER (WHERE month_start >= DATE '2021-10-01') AS recent_sq,
           sum(n1 + n2) FILTER (WHERE month_start < DATE '2021-10-01') AS prior_low,
           sum(n1 + n2) FILTER (WHERE month_start >= DATE '2021-10-01') AS recent_low
    FROM mart.business_month
    WHERE month_start >= DATE '2021-07-01' AND month_start < DATE '2022-01-01'
    GROUP BY business_id
), rates AS (
    SELECT business_id, prior_n, recent_n,
           prior_sum::numeric / NULLIF(prior_n, 0) AS prior_mean,
           recent_sum::numeric / NULLIF(recent_n, 0) AS recent_mean,
           CASE WHEN prior_n > 1
                THEN GREATEST((prior_sq - (prior_sum * prior_sum)::numeric / prior_n) / (prior_n - 1), 0)
           END AS prior_var,
           CASE WHEN recent_n > 1
                THEN GREATEST((recent_sq - (recent_sum * recent_sum)::numeric / recent_n) / (recent_n - 1), 0)
           END AS recent_var,
           100.0 * (recent_low::numeric / NULLIF(recent_n, 0)
                    - prior_low::numeric / NULLIF(prior_n, 0)) AS low_change_pp,
           prior_n >= 20 AND recent_n >= 20 AS eligible,
           prior_n > 0 AND recent_n > 0
               AND 2 * (recent_sum * prior_n - prior_sum * recent_n) <= -prior_n * recent_n AS drop_at_least_half
    FROM quarters
), scored AS (
    SELECT business_id, prior_n, recent_n, prior_mean, recent_mean,
           recent_mean - prior_mean AS delta_stars, low_change_pp,
           (recent_mean - prior_mean) / NULLIF(SQRT(prior_var / prior_n + recent_var / recent_n), 0) AS welch_t,
           eligible, eligible AND drop_at_least_half AS flagged
    FROM rates
)
SELECT business_id, prior_n, recent_n, ROUND(prior_mean,2) AS prior_mean, ROUND(recent_mean,2) AS recent_mean,
       ROUND(delta_stars,2) AS delta_stars, ROUND(low_change_pp,2) AS low_change_pp, ROUND(welch_t,2) AS welch_t,
       eligible, flagged,
       flagged AND COALESCE(welch_t <= -1.96, false) AS high_confidence_flag
FROM scored;