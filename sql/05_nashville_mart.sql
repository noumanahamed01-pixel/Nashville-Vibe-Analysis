BEGIN;
ANALYZE core.business;
ANALYZE core.checkin;
ANALYZE core.review;
ANALYZE core.tip;
ANALYZE core."user";

DO $scope$
BEGIN
	IF EXISTS(
		SELECT 1  from core.business
		WHERE UPPER(btrim(city)) = 'NASHVILLE' AND UPPER(BTRIM(state)) = 'TN'
			AND (city <> 'Nashville' or state <> 'TN')
	)THEN
		RAISE EXCEPTION 'Normalize city and state in core.business before building this mart';
	END IF;
END;
$scope$;

-- -- 1. Business dimension view (6,968 Nashville, TN listings)
CREATE OR REPLACE VIEW mart.v_business AS
SELECT DISTINCT business_id,
	trim(name) as Business_Name,
	is_open,
	coalesce(nullif(btrim(postal_code),''),'UnKnown') as zip_code,
	latitude,
	longitude,
	stars as snapshot_stars,
	review_count as snapshot_review_count
FROM core.business
WHERE city = 'Nashville' AND state = 'TN';	

-- select * from mart.v_business limit 5

-- -- 2. Calender Spine (24 months: Jan 2020 - Dec 2021)
CREATE OR REPLACE VIEW mart.dim_month AS
SELECT d::date AS month_start,
	(d + interval '1 month')::date month_end,
	extract(year FROM d)::integer AS report_year,
	extract(quarter from d)::integer AS quarter_no
FROM generate_series(timestamp '2020-01-01', timestamp '2021-12-01', interval '1 month') as months(d);

-- select * from mart.dim_month

	




