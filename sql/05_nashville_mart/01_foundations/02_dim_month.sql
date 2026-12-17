-- -- 2. Calender Spine (24 months: Jan 2020 - Dec 2021)
CREATE OR REPLACE VIEW mart.dim_month AS
SELECT d::date AS month_start, (d + interval '1 month')::date AS month_end,
       extract(year FROM d)::integer AS report_year,
       extract(quarter FROM d)::integer AS quarter_no
FROM generate_series(timestamp '2020-01-01', timestamp '2021-12-01',
                     interval '1 month') AS months(d);

-- select * from mart.dim_month;