SELECT provider_type, 
place_of_srvc,
SUM(tot_srvcs) AS total_services,
SUM(tot_srvcs*avg_mdcr_pymt_amt) AS total_paid,
ROUND((SUM(avg_mdcr_pymt_amt)/ SUM(avg_mdcr_alowd_amt))*100.00,2) AS overall_ratio
FROM medicare_provider_service
GROUP BY provider_type, place_of_srvc
HAVING SUM(tot_srvcs) > 5000 AND SUM(tot_srvcs*avg_mdcr_pymt_amt) > 25000
ORDER BY overall_ratio DESC
LIMIT 20


