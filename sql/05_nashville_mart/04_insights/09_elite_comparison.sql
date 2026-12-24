-- 9. Materialized 2021 Elite Reviewer Contrast
DROP MATERIALIZED VIEW IF EXISTS mart.elite_2021 CASCADE;
CREATE MATERIALIZED VIEW mart.elite_2021 AS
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
           ROUND(avg(stars) FILTER (WHERE status = 'listed'),2) AS listed_mean,
           ROUND(avg(stars) FILTER (WHERE status = 'unlisted'),2) AS unlisted_mean
    FROM labeled
    GROUP BY 1
)
SELECT *, ROUND(CASE WHEN listed_n >= 10 AND unlisted_n >= 10
               THEN listed_mean - unlisted_mean END,2) AS gap_stars
FROM by_venue;

CREATE UNIQUE INDEX uq_mart_elite_2021 ON mart.elite_2021 (business_id);

COMMIT;