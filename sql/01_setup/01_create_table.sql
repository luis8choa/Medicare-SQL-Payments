-- Slim schema for CMS Medicare Physician & Other Practitioners - by Provider and Service
-- Source columns confirmed against PHY_R26_P05_V10_D24_Prov_Svc.csv (2024 release)

CREATE TABLE medicare_provider_service (
    -- Identity
    rndrng_npi              BIGINT NOT NULL,
    provider_type           VARCHAR(100),
    provider_credentials    VARCHAR(50),
    entity_code             CHAR(1),          -- I or O

    -- Geography
    state_abbr              CHAR(2),
    ruca_code               NUMERIC(3,1),      -- e.g. 1, 4.2, 10.3; blank in source -> NULL
    zip5                    CHAR(5),

    -- Procedure
    hcpcs_cd                VARCHAR(5) NOT NULL,
    hcpcs_desc              TEXT,
    hcpcs_drug_ind          CHAR(1),
    place_of_srvc           CHAR(1),           -- F or O

    -- Volume
    tot_benes               INTEGER,
    tot_srvcs               NUMERIC(10,1),     -- CMS apportions services across claims/providers -> can be fractional (e.g. 28487.8)
    tot_bene_day_srvcs      INTEGER,

    -- Money
    avg_sbmtd_chrg          NUMERIC(12,2),
    avg_mdcr_alowd_amt      NUMERIC(12,2),
    avg_mdcr_pymt_amt       NUMERIC(12,2),
    avg_mdcr_stdzd_amt      NUMERIC(12,2)
);

-- Indexes for analytical queries
CREATE INDEX idx_provider_type ON medicare_provider_service(provider_type);
CREATE INDEX idx_state ON medicare_provider_service(state_abbr);
CREATE INDEX idx_hcpcs ON medicare_provider_service(hcpcs_cd);
CREATE INDEX idx_npi ON medicare_provider_service(rndrng_npi);
