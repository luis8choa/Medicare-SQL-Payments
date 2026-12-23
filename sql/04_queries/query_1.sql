-- Q1: Top 15 provider specialties by number of records
-- Question: which specialties show up most often in the dataset?
-- Note: a record is one provider x HCPCS code x place of service, so this
--       measures breadth of billing activity, not volume of services or payments.
SELECT provider_type, COUNT(*) AS n_records
FROM medicare_provider_service
GROUP BY provider_type
ORDER BY COUNT(*) DESC
LIMIT 15;
