-- 9. VIEW 2021 Elite Reviewer Contrast
-- Null-handling note (verified against 2021 Nashville reviews, n = 44,984):
--   - u.user_id IS NULL -> 'unknown' (0 rows; retained as a defensive guard)
--   - u.elite IS NULL   -> 'unlisted' (34,875 rows; ETL stores empty elite values as NULL)
--   - Non-null elite    -> 'listed' if 2021 is present, else 'unlisted' (10,109 rows have elite years)
CREATE OR REPLACE VIEW mart.elite_2021 AS
WITH labeled AS (
    SELECT r.business_id,
           r.stars,
           CASE
               WHEN u.user_id IS NULL THEN 'unknown'
               WHEN '2021' = ANY(string_to_array(replace(u.elite, ' ', ''), ','))
                    THEN 'listed'
               ELSE 'unlisted'
           END AS status
    FROM core.review AS r
    JOIN mart.v_business AS b USING (business_id)
    LEFT JOIN core."user" AS u USING (user_id)
    WHERE r.date >= DATE '2021-01-01' AND r.date < DATE '2022-01-01'
      AND r.stars IN (1, 2, 3, 4, 5)
), by_venue AS (
    SELECT business_id,
           count(*) FILTER (WHERE status = 'listed') AS listed_n,
           count(*) FILTER (WHERE status = 'unlisted') AS unlisted_n,
           count(*) FILTER (WHERE status = 'unknown') AS unknown_n,
           avg(stars) FILTER (WHERE status = 'listed') AS listed_mean,
           avg(stars) FILTER (WHERE status = 'unlisted') AS unlisted_mean
    FROM labeled
    GROUP BY 1
)
SELECT business_id,
       listed_n,
       unlisted_n,
       unknown_n,
       listed_mean,
       unlisted_mean,
       CASE
           WHEN listed_n >= 10 AND unlisted_n >= 10
           THEN listed_mean - unlisted_mean
       END AS gap_stars
FROM by_venue;