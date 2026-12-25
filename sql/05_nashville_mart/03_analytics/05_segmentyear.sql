-- 5. Segment Annual Summary view (layered over materialized hubs).
CREATE OR REPLACE VIEW mart.segment_year AS
WITH annual AS (
	SELECT business_id,
		EXTRACT (YEAR FROM month_start)::INT AS report_year,
		SUM(review_n) AS review_n,
		SUM(stars_n) AS stars_sum,
		SUM(n1 + n2) AS low_n,
		SUM(checkin_n) AS checkin_n,
		SUM(tip_n) AS tip_n
	FROM mart.business_month
	GROUP BY 1,2
), segments AS (
	SELECT business_id,
		'ZIP' AS segment_type, -- ZIP and Category are the two segments we will use for analysis
		zip_code As segment
	FROM mart.v_business
	UNION ALL
	SELECT business_id,
		'Category',
		category 
	FROM mart.bridge_business_category
)
SELECT 
	a.report_year,
	s.segment_type,
	s.segment,
	COUNT(*) AS listing_n,
	COUNT(*) FILTER (WHERE b.is_open) AS is_open,
	COUNT(b.is_open) AS known_status_n,
	COUNT(*) FILTER (WHERE a.review_n > 0 ) AS reviewed_listing_n,
	SUM(a.review_n) AS review_n,
	SUM(a.stars_sum) AS stars_sum,
	SUM(a.low_n) AS low_n,
	ROUND(SUM(a.stars_sum) / NULLIF(SUM(a.review_n),0),2) AS avg_stars,
	SUM(a.checkin_n) AS checkin_n,
	SUM(a.tip_n) AS tip_n,
	a.business_id
FROM annual AS a
JOIN mart.v_business as b USING (business_id)
JOIN segments AS s USING (business_id)
GROUP BY a.report_year, s.segment_type, s.segment, a.business_id;

SELECT * FROM mart.segment_year;