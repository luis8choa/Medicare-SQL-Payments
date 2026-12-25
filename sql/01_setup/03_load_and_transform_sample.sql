-- Loads the 10k sample into staging, then casts/filters down to the slim
-- target table. Re-runnable: both tables are cleared first.

TRUNCATE staging_medicare_provider_service;
TRUNCATE medicare_provider_service;

-- Server-side COPY: the path is resolved inside the postgres container,
-- where docker-compose.yml mounts ./data as /data:ro.
COPY staging_medicare_provider_service
FROM '/data/processed/sample_10k.csv'
WITH (FORMAT csv, HEADER true, DELIMITER ',');

-- NULLIF(col, '') turns a blank source cell into NULL before casting --
-- casting '' directly to numeric/integer raises an error, and CMS files do
-- occasionally suppress low-count cells with a blank rather than a number.
INSERT INTO medicare_provider_service (
    rndrng_npi,
    provider_type,
    provider_credentials,
    entity_code,
    state_abbr,
    ruca_code,
    zip5,
    hcpcs_cd,
    hcpcs_desc,
    hcpcs_drug_ind,
    place_of_srvc,
    tot_benes,
    tot_srvcs,
    tot_bene_day_srvcs,
    avg_sbmtd_chrg,
    avg_mdcr_alowd_amt,
    avg_mdcr_pymt_amt,
    avg_mdcr_stdzd_amt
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
