-- Casts staging (all TEXT) into the slim typed table. Same logic as the INSERT in
-- 03_load_and_transform_sample.sql, but without the TRUNCATE/COPY of the 10k sample,
-- so it works for any file loaded into staging (e.g. the full CMS file).
-- Run by scripts/load_full_file.sh after the CSV is in staging.

INSERT INTO medicare_provider_service (
    rndrng_npi, provider_type, provider_credentials, entity_code,
    state_abbr, ruca_code, zip5,
    hcpcs_cd, hcpcs_desc, hcpcs_drug_ind, place_of_srvc,
    tot_benes, tot_srvcs, tot_bene_day_srvcs,
    avg_sbmtd_chrg, avg_mdcr_alowd_amt, avg_mdcr_pymt_amt, avg_mdcr_stdzd_amt
)
SELECT
    rndrng_npi::BIGINT,
    rndrng_prvdr_type,
    rndrng_prvdr_crdntls,
    rndrng_prvdr_ent_cd,
    rndrng_prvdr_state_abrvtn,
    NULLIF(rndrng_prvdr_ruca, '')::NUMERIC(3,1),
    rndrng_prvdr_zip5,
    hcpcs_cd,
    hcpcs_desc,
    hcpcs_drug_ind,
    place_of_srvc,
    NULLIF(tot_benes, '')::INTEGER,
    NULLIF(tot_srvcs, '')::NUMERIC(10,1),
    NULLIF(tot_bene_day_srvcs, '')::INTEGER,
    NULLIF(avg_sbmtd_chrg, '')::NUMERIC(12,2),
    NULLIF(avg_mdcr_alowd_amt, '')::NUMERIC(12,2),
    NULLIF(avg_mdcr_pymt_amt, '')::NUMERIC(12,2),
    NULLIF(avg_mdcr_stdzd_amt, '')::NUMERIC(12,2)
FROM staging_medicare_provider_service;
