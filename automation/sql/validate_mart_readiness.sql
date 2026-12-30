-- Preflight check for the two reporting views used by the workflow.
-- A zero flagged-business count is NOT a validation failure; it can be a valid result.

WITH segment_check AS (
    SELECT COUNT(*) AS segment_year_rows
    FROM mart.segment_year
),
priority_check AS (
    SELECT
        COUNT(*) AS priority_rows,
        COUNT(*) FILTER (WHERE eligible) AS eligible_businesses,
        COUNT(*) FILTER (WHERE flagged) AS flagged_businesses
    FROM mart.priority
)
SELECT
    s.segment_year_rows,
    p.priority_rows,
    p.eligible_businesses,
    p.flagged_businesses,
    (s.segment_year_rows > 0 AND p.priority_rows > 0) AS is_valid
FROM segment_check AS s
CROSS JOIN priority_check AS p;
