-- 6. Materialized Check-in Hourly Heatmap
-- DROP MATERIALIZED VIEW IF EXISTS mart.checkin_hour CASCADE;
CREATE MATERIALIZED VIEW mart.checkin_hour AS
SELECT c.business_id, date_trunc('month', c.date)::date AS month_start,
       extract(isodow FROM c.date)::integer AS iso_day,
       extract(hour FROM c.date)::integer AS hour_no, count(*) AS checkin_n
FROM core.checkin AS c
JOIN mart.v_business AS b USING (business_id)
WHERE c.date >= (SELECT min(month_start) FROM mart.dim_month)
  AND c.date < (SELECT max(month_end) FROM mart.dim_month)
GROUP BY 1, 2, 3, 4;

CREATE UNIQUE INDEX uq_mart_checkin_hour ON mart.checkin_hour (business_id, month_start, iso_day, hour_no);