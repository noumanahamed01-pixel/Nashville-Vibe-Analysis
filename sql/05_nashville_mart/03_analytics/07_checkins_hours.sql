-- 6. Materialized Check-in Hourly Heatmap
DROP VIEW IF EXISTS mart.checkin_hour CASCADE;
CREATE VIEW mart.checkin_hour AS
SELECT c.business_id, date_trunc('month', c.date)::date AS month_start,
       extract(isodow FROM c.date)::integer AS iso_day, -- This extracts the day of the week as an integer, where 1 represents Monday and 7 represents Sunday
       extract(hour FROM c.date)::integer AS hour_no, count(*) AS checkin_n -- This isolates the specific hour, from 0 to 23, from the timestamp
FROM core.checkin AS c
JOIN mart.v_business AS b USING (business_id)
WHERE c.date >= (SELECT min(month_start) FROM mart.dim_month)
  AND c.date < (SELECT max(month_end) FROM mart.dim_month)
GROUP BY 1, 2, 3, 4;

