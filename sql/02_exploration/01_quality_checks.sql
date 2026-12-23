-- Run right after loading (scripts/load_full_file.sh). These checks tell you what the data really looks like
-- before you trust any analysis query. Fill the README "Rows" field from check 1.

-- 1. Size of the dataset
SELECT COUNT(*)                      AS n_rows,
       COUNT(DISTINCT rndrng_npi)         AS n_providers,
       COUNT(DISTINCT hcpcs_cd)      AS n_hcpcs_codes,
       COUNT(DISTINCT provider_type) AS n_specialties,
       COUNT(DISTINCT state_abbr)    AS n_states
FROM medicare_provider_service;

-- 2. Grain check: one row per provider x HCPCS x place of service.
--    Expect zero rows. If rows come back, the grain assumption is wrong.
SELECT rndrng_npi, hcpcs_cd, place_of_srvc, COUNT(*) AS n
FROM medicare_provider_service
GROUP BY rndrng_npi, hcpcs_cd, place_of_srvc
HAVING COUNT(*) > 1
LIMIT 20;

-- 3. Missing values in the columns the queries depend on
SELECT COUNT(*) FILTER (WHERE provider_type      IS NULL) AS null_provider_type,
       COUNT(*) FILTER (WHERE state_abbr         IS NULL) AS null_state,
       COUNT(*) FILTER (WHERE hcpcs_cd           IS NULL) AS null_hcpcs,
       COUNT(*) FILTER (WHERE place_of_srvc      IS NULL) AS null_place,
       COUNT(*) FILTER (WHERE tot_srvcs          IS NULL) AS null_srvcs,
       COUNT(*) FILTER (WHERE avg_sbmtd_chrg     IS NULL) AS null_charge,
       COUNT(*) FILTER (WHERE avg_mdcr_alowd_amt IS NULL) AS null_allowed,
       COUNT(*) FILTER (WHERE avg_mdcr_pymt_amt  IS NULL) AS null_payment
FROM medicare_provider_service;

-- 4. Category values (expect F/O for place of service and Y/N for the drug flag)
SELECT place_of_srvc, hcpcs_drug_ind, COUNT(*) AS n
FROM medicare_provider_service
GROUP BY place_of_srvc, hcpcs_drug_ind
ORDER BY n DESC;

-- 5. Rows that Q3 silently excludes (billed charge missing or zero)
SELECT COUNT(*) AS rows_without_positive_charge
FROM medicare_provider_service
WHERE avg_sbmtd_chrg IS NULL OR avg_sbmtd_chrg <= 0;

-- 6. Payment above allowed amount should not happen. Expect 0 or very few.
SELECT COUNT(*) AS payment_above_allowed
FROM medicare_provider_service
WHERE avg_mdcr_pymt_amt > avg_mdcr_alowd_amt;

-- 7. Rows lost in the staging -> slim transform. Expect equal counts.
--    (Skip if you dropped the staging table with --drop-staging.)
SELECT (SELECT COUNT(*) FROM staging_medicare_provider_service) AS staging_rows,
       (SELECT COUNT(*) FROM medicare_provider_service)         AS slim_rows;
