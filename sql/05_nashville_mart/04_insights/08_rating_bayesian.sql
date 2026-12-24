-- Corrected Bayesian Weighted 2021 Rating View (Partitioned by City)
DROP view if exists mart.rating_2021 cascade;
CREATE OR REPLACE VIEW mart.rating_2021 AS
WITH totals AS (
	SELECT 
		b.business_id,
		b.city,
		SUM(bm.stars_n) AS star_sum,
		SUM(bm.review_n) AS review_n
	FROM mart.business_month bm
	INNER JOIN mart.v_business b ON bm.business_id=b.business_id
	WHERE bm.month_start >= DATE '2021-01-01' AND bm.month_start < DATE '2022-01-01'
	GROUP BY b.business_id, b.city
	HAVING SUM(bm.review_n) > 0
), scores AS (
	SELECT 
		*,
		SUM(star_sum) OVER(PARTITION BY city)::numeric / NULLIF(SUM(review_n) OVER(PARTITION BY city),0) AS city_mean
	FROM totals
)
SELECT 
	business_id,
	city,
	review_n,
	ROUND(star_sum::numeric / review_n,2) AS raw_mean,
	ROUND(city_mean,2) AS city_mean,
	ROUND((star_sum +20 * city_mean) / (review_n + 20),2) AS adjusted_mean
FROM scores;