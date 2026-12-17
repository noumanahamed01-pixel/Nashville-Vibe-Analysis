-- 4. Materialized Consolidated Monthly Fact (167,232 rows)
DROP MATERIALIZED VIEW  IF EXISTS mart.business_month CASCADE;
CREATE MATERIALIZED VIEW mart.business_month AS 
WITH reviews AS (
	SELECT r.business_id,
		date_trunc('month',r.date)::date as month_start,
		COUNT(*) AS review_n,
		SUM(ROUND(r.stars)::int)AS star_n,
		COUNT(*) FILTER (WHERE r.stars = 1) AS n1,
		COUNT(*) FILTER (WHERE r.stars = 2) AS n2,
		COUNT(*) FILTER (WHERE r.stars = 3) AS n3,
		COUNT(*) FILTER (WHERE r.stars = 4) AS n4,
		COUNT(*) FILTER (WHERE r.stars = 5) AS n5,
		SUM(r.useful) AS useful_n,
		SUM(r.cool) AS cool_n,
		SUM(r.funny) AS funny_n
	FROM core.review AS r
	WHERE r.date >= (SELECT MIN(month_start) FROM mart.dim_month)
		AND r.date < (SELECT MAX(month_end) FROM mart.dim_month)
	GROUP BY 1,2
), checkin AS (
	SELECT c.business_id,
		date_trunc('month',c.date)AS month_start,
		COUNT(*) AS checkin_n
	FROM core.checkin AS c
	WHERE c.date >= (SELECT MIN(month_start) FROM mart.dim_month)
		AND c.date < (SELECT MAX(month_end) FROM mart.dim_month)
	GROUP BY 1,2
), tip AS (
	SELECT t.business_id,
		date_trunc('month',t.date) as month_start,
		COUNT(*) AS tip_n,
		SUM(t.compliment_count) AS compliment_n
	FROM core.tip AS t
	WHERE t.date >= (SELECT MIN(month_start) FROM mart.dim_month)
		AND t.date < (SELECT MAX(month_end) FROM mart.dim_month)
	GROUP BY 1,2
)
SELECT b.business_id,
	   m.month_start,
	   TO_CHAR(m.month_start, 'Mon') AS month_name,
	COALESCE(r.review_n,0) AS review_n,
	COALESCE(r.star_n,0) AS stars_n,
	COALESCE(r.n1,0) AS n1,
	COALESCE(r.n2,0) AS n2,
	COALESCE(r.n3,0) AS n3,
	COALESCE(r.n4,0) AS n4,
	COALESCE(r.n5,0) AS n5,
	COALESCE(r.useful_n,0) AS useful_n,
	COALESCE(r.cool_n,0) AS cool_n,
	COALESCE(r.funny_n,0) AS funny_n,
	COALESCE(c.checkin_n,0) AS checkin_n,
	COALESCE(t.tip_n,0) AS tip_n,
	COALESCE(t.compliment_n,0) AS compliment_n
FROM mart.v_business AS b
CROSS JOIN mart.dim_month AS m
LEFT JOIN reviews As r USING (business_id,month_start)
LEFT JOIN checkin AS c USING (business_id,month_start)
LEFT JOIN tip As t USING (business_id,month_start);

CREATE UNIQUE INDEX uq_mart_biz_month ON mart.business_month (business_id, month_start);
CREATE INDEX idx_mart_biz_month_date ON mart.business_month (month_start, business_id);

-- SELECT * FROM mart.business_month limit 100;