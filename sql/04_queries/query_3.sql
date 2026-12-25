-- Q3: Allowed-to-billed ratio ("compression ratio") by specialty
-- Method (A): AVG(allowed / billed) per record, as a percentage. Every record
--             weighs the same, whatever its volume.
--             Method (B), SUM(allowed) / SUM(billed), weighs by dollars. They
--             answer different questions; this query uses (A).
-- Filter: records with no positive billed charge are excluded (division by zero).
-- Filter: specialties need at least 100 records (>=, so exactly 100 qualifies).
-- n_records counts provider x code x place-of-service rows, not distinct providers.
--         For distinct providers use COUNT(DISTINCT rndrng_npi).
SELECT provider_type,
  COUNT(*) AS n_records,
  ROUND(AVG(avg_mdcr_alowd_amt / NULLIF(avg_sbmtd_chrg, 0)) * 100.00, 2) AS compression_ratio
FROM medicare_provider_service
WHERE avg_sbmtd_chrg > 0
GROUP BY provider_type
HAVING COUNT(*) >= 100
ORDER BY compression_ratio ASC;
