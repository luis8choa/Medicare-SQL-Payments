SELECT state_abbr,
ROUND((SUM(avg_mdcr_pymt_amt) / NULLIF(SUM(avg_mdcr_alowd_amt),0)) * 100.00,2) AS overall_ratio,
ROUND((AVG(avg_mdcr_pymt_amt / NULLIF(avg_mdcr_alowd_amt,0)))*100.00,2) AS average_ratio
FROM medicare_provider_service
GROUP BY state_abbr 
ORDER BY overall_ratio DESC