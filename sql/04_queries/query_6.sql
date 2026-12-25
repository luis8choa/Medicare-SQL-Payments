SELECT provider_type,
COUNT(DISTINCT rndrng_npi) AS providers,
COUNT(*) AS n_records,
SUM(tot_srvcs) AS total_services,
SUM(tot_benes) AS total_beneficiaries
FROM medicare_provider_service
GROUP BY provider_type
ORDER BY providers DESC