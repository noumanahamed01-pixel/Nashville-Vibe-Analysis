-- Node: Priority(Q3-Q4)
SELECT 
  b.business_name,
  p.prior_n AS Q3_Reviews,
  p.recent_n AS Q4_Reviews,
  ROUND(p.prior_mean, 2) AS Q3_Avg_Rating,
  ROUND(p.recent_mean, 2) AS Q4_Avg_Rating,
  ROUND(p.delta_stars, 2) AS Change_stars,
  ROUND(p.low_change_pp, 1) AS Low_Rating_change_pp,
  Round(p.welch_t::numeric, 2) As Welch_t,
  p.welch_df,
  p.status
FROM mart.priority AS p 
JOIN mart.v_business AS b USING(business_id)
WHERE p.flagged IS TRUE
ORDER BY p.welch_t ASC;
