-- -- 1. Business dimension view (6,968 Nashville, TN listings)
CREATE OR REPLACE VIEW mart.v_business AS
SELECT DISTINCT business_id,
	trim(name) as Business_Name,
	is_open,
	categories,
	coalesce(nullif(btrim(postal_code),''),'UnKnown') as zip_code,
	latitude,
	longitude,
	stars as snapshot_stars,
	review_count as snapshot_review_count,
	city
FROM core.business
WHERE city = 'Nashville' AND state = 'TN';	

-- select * from mart.v_business limit 5;