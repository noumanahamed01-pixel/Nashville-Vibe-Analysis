-- Run by the two count nodes before the IF gate. Both counts must be greater than 0.

-- Node: Total_Segment_Year_Row_Count
SELECT COUNT(*) AS Total_Segment_count FROM mart.segment_year;

-- Node: Total_Priority_Row_Count
SELECT COUNT(*) AS Total_Priority_count FROM mart.priority;
