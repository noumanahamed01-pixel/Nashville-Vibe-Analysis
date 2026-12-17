-- 3. Materialized Category Bridge (32,370 pairs)
-- DROP MATERIALIZED VIEW IF EXISTS mart.bridge_business_category CASCADE;
CREATE MATERIALIZED VIEW mart.bridge_business_category AS
SELECT DISTINCT b.business_id, COALESCE(tags.category, 'Uncategorized') AS category
FROM mart.v_business AS b
LEFT JOIN LATERAL (
    SELECT btrim(token) AS category
    FROM unnest(string_to_array(b.categories, ',')) AS parts(token)
    WHERE lower(btrim(token)) NOT IN ('', 'null')
) AS tags ON true;


-- select * from mart.bridge_business_category order by business_id;