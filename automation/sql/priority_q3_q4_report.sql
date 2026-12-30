SELECT
    b.business_name,
    b.zip_code,
    p.prior_n,
    p.recent_n,
    ROUND(p.prior_mean, 3) AS q3_stars,
    ROUND(p.recent_mean, 3) AS q4_stars,
    ROUND(p.delta_stars, 3) AS change_stars,
    ROUND(p.low_change_pp, 2) AS low_rating_change_pp,
    ROUND(p.welch_t, 3) AS welch_t,
    p.eligible,
    p.flagged,
    p.high_confidence_flag
FROM mart.priority AS p
JOIN mart.v_business AS b USING (business_id)
WHERE p.flagged
ORDER BY p.delta_stars, p.recent_n DESC, b.business_name;
