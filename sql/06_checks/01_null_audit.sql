-- Check is_open distribution (handles integer 0/1; use TRUE/FALSE if boolean)
SELECT is_open, COUNT(*) AS business_count
FROM core.business
GROUP BY is_open
ORDER BY is_open NULLS LAST;

-- Check elite values and missing user matches
SELECT
    CASE
        WHEN u.user_id IS NULL THEN 'missing_user'
        WHEN u.elite IS NULL THEN 'null_elite'
        WHEN TRIM(u.elite) = '' THEN 'blank_elite'
        WHEN LOWER(TRIM(u.elite)) = 'none' THEN 'literal_none'
        ELSE 'has_value'
    END AS elite_state,
    COUNT(*) AS user_rows
FROM (SELECT DISTINCT user_id FROM core.review) r
LEFT JOIN core.users u ON u.user_id = r.user_id
GROUP BY 1
ORDER BY 2 DESC;