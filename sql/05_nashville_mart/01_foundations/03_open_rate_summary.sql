CREATE OR REPLACE VIEW mart.open_rate_summary AS
SELECT
    COUNT(*) AS total_businesses,
    COUNT(*) FILTER (WHERE is_open::int = 1) AS open_businesses,
    COUNT(*) FILTER (WHERE is_open::int = 0) AS closed_businesses,
    COUNT(*) FILTER (WHERE is_open IS NULL) AS unknown_status_businesses,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE is_open::int = 1) / NULLIF(COUNT(*) FILTER (WHERE is_open IS NOT NULL), 0), 2
    ) AS open_rate_pct_known
FROM mart.v_business;