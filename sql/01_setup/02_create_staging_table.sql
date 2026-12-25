-- Staging table: mirrors the raw CSV column-for-column, in order.
-- Every column is TEXT on purpose. COPY into a typed column fails the whole
-- statement on the first bad value (blank where a number is expected, a
-- suppression marker, stray whitespace, encoding artifact, etc.). TEXT
-- always accepts the load; casting/validation happens explicitly in the
-- transform step (03_load_and_transform_sample.sql), where a bad value
-- becomes a visible NULL or a caught error instead of an aborted COPY.

CREATE TABLE staging_medicare_provider_service (
    rndrng_npi                      TEXT,
    rndrng_prvdr_last_org_name      TEXT,
    rndrng_prvdr_first_name         TEXT,
    rndrng_prvdr_mi                 TEXT,
    rndrng_prvdr_crdntls            TEXT,
    rndrng_prvdr_ent_cd              TEXT,
    rndrng_prvdr_st1                TEXT,
    rndrng_prvdr_st2                TEXT,
    rndrng_prvdr_city               TEXT,
    rndrng_prvdr_state_abrvtn       TEXT,
    rndrng_prvdr_state_fips         TEXT,
    rndrng_prvdr_zip5               TEXT,
    rndrng_prvdr_ruca               TEXT,
    rndrng_prvdr_ruca_desc          TEXT,
    rndrng_prvdr_cntry              TEXT,
    rndrng_prvdr_type               TEXT,
    rndrng_prvdr_mdcr_prtcptg_ind   TEXT,
    hcpcs_cd                        TEXT,
    hcpcs_desc                      TEXT,
    hcpcs_drug_ind                  TEXT,
    place_of_srvc                   TEXT,
    tot_benes                       TEXT,
    tot_srvcs                       TEXT,
    tot_bene_day_srvcs              TEXT,
    avg_sbmtd_chrg                  TEXT,
    avg_mdcr_alowd_amt              TEXT,
    avg_mdcr_pymt_amt               TEXT,
    avg_mdcr_stdzd_amt              TEXT
);
