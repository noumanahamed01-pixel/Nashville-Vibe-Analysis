CREATE OR REPLACE VIEW mart.open_rate_summary AS
SELECT
    COUNT(*) AS total_businesses,
    COUNT(*) FILTER (WHERE is_open::int = 1) AS open_businesses,
    COUNT(*) FILTER (WHERE is_open::int = 0) AS closed_businesses,
    ROUND(
        100.0 * AVG(CASE WHEN is_open::int = 1 THEN 1.0 ELSE 0.0 END),
        2
    ) AS open_rate_pct
FROM mart.v_business;