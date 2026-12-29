CREATE OR REPLACE VIEW mart.yearly_star_ratings AS 
WITH yearly_stars AS (
	SELECT 
		bm.business_id,
		EXTRACT(YEAR FROM bm.month_start)::int AS year,
		SUM(bm.n1)::int AS star_1,
		SUM(bm.n2)::int AS star_2,
		SUM(bm.n3)::int AS star_3,
		SUM(bm.n4)::int AS star_4,
		SUM(bm.n5)::int AS star_5
	FROM mart.business_month bm
	INNER JOIN mart.v_business b
		ON bm.business_id=b.business_id
	WHERE bm.month_start >= (SELECT MIN(month_start) FROM mart.dim_month) AND bm.month_start < (SELECT MAX(month_end) FROM mart.dim_month)
	GROUP BY bm.business_id, EXTRACT(YEAR FROM bm.month_start)::int
	ORDER BY EXTRACT(YEAR FROM bm.month_start)::int ASC
)
SELECT
    ys.business_id,
    ys.year,
    s.stars,
    s.review_count
FROM yearly_stars ys
CROSS JOIN LATERAL (
    VALUES
        (1, ys.star_1),
        (2, ys.star_2),
        (3, ys.star_3),
        (4, ys.star_4),
        (5, ys.star_5)
) AS s(stars, review_count);
