SELECT
    report_year,
    segment_type,
    segment,
    listing_n,
    is_open,
    known_status_n,
    reviewed_listing_n,
    review_n,
    stars_sum,
    low_n,
    avg_stars,
    checkin_n,
    tip_n,
    business_id
FROM mart.segment_year
ORDER BY report_year, segment_type, segment, business_id;
