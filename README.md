# Medicare Provider Utilization & Payment Analysis

> SQL-first analytics on CMS Medicare Part B provider-level payment data.

**Author:** [Luis Ochoa](https://www.linkedin.com/in/luisochoad)

---

## Project Purpose

<!-- TODO: 2–3 sentences on why this analysis exists and what questions it answers. -->

## Data Source & License

| Field | Value |
|---|---|
| Dataset | CMS Medicare Physician & Other Practitioners – by Provider and Service |
| Publisher | Centers for Medicare & Medicaid Services (CMS) |
| Access | [data.cms.gov](https://data.cms.gov) |
| License | U.S. Government Works (per the [data.gov catalog entry](https://catalog.data.gov/dataset/medicare-physician-other-practitioners-by-provider-and-service-23337)) |
| Year(s) | 2024 (file `PHY_R26_P05_V10_D24_Prov_Svc.csv`) |
| Rows | <!-- TODO: fill in after loading --> |

> Raw CSVs are excluded from version control (see `.gitignore`). Download from CMS and place in `data/raw/`.

## Schema

Two tables, created by `sql/01_setup/`:

- `staging_medicare_provider_service`: the raw CSV, 28 columns, all `TEXT`, so a bad cell never aborts the load.
- `medicare_provider_service`: the slim, typed table the queries use (18 columns, below). `04_transform_staging_to_slim.sql` casts staging into it; blank cells become `NULL`.

**Grain:** one row per provider (NPI) x HCPCS code x place of service (`F` = facility, `O` = non-facility). Check 2 of `sql/02_exploration/01_quality_checks.sql` verifies it (must return 0 rows).

| Table column | CMS column | Type | Description |
|---|---|---|---|
| rndrng_npi | Rndrng_NPI | BIGINT | Provider NPI |
| provider_type | Rndrng_Prvdr_Type | VARCHAR(100) | Specialty |
| provider_credentials | Rndrng_Prvdr_Crdntls | VARCHAR(50) | Credentials |
| entity_code | Rndrng_Prvdr_Ent_Cd | CHAR(1) | `I` individual, `O` organization |
| state_abbr | Rndrng_Prvdr_State_Abrvtn | CHAR(2) | Provider state |
| ruca_code | Rndrng_Prvdr_RUCA | NUMERIC(3,1) | Rural-urban code |
| zip5 | Rndrng_Prvdr_Zip5 | CHAR(5) | ZIP code |
| hcpcs_cd | HCPCS_Cd | VARCHAR(5) | Procedure / service code |
| hcpcs_desc | HCPCS_Desc | TEXT | Code description |
| hcpcs_drug_ind | HCPCS_Drug_Ind | CHAR(1) | Drug flag (`Y`/`N`) |
| place_of_srvc | Place_Of_Srvc | CHAR(1) | `F` facility, `O` non-facility |
| tot_benes | Tot_Benes | INTEGER | Distinct beneficiaries |
| tot_srvcs | Tot_Srvcs | NUMERIC(10,1) | Total services (can be fractional) |
| tot_bene_day_srvcs | Tot_Bene_Day_Srvcs | INTEGER | Beneficiary-day services |
| avg_sbmtd_chrg | Avg_Sbmtd_Chrg | NUMERIC(12,2) | Average submitted charge |
| avg_mdcr_alowd_amt | Avg_Mdcr_Alowd_Amt | NUMERIC(12,2) | Average Medicare allowed amount |
| avg_mdcr_pymt_amt | Avg_Mdcr_Pymt_Amt | NUMERIC(12,2) | Average Medicare payment |
| avg_mdcr_stdzd_amt | Avg_Mdcr_Stdzd_Amt | NUMERIC(12,2) | Average standardized payment |

> This dataset has no denials. It measures utilization and payments, so the analysis here is about payment behavior, not denial prediction.

## How to Run Locally

### Prerequisites
- Docker & Docker Compose
- Python 3.10+

### 1 — Start Postgres

```bash
# Core services only
docker compose up -d

# Core + pgAdmin (http://localhost:5050)
docker compose --profile pgadmin up -d
```

Default credentials are in `docker-compose.yml`; override with a `.env` file (not committed — see `.gitignore`):

```
POSTGRES_USER=medicare_user
POSTGRES_PASSWORD=your_secure_password
POSTGRES_PORT=5434   # host port; defaults to 5434 to avoid clashing with a local Postgres install
PGADMIN_EMAIL=admin@local.dev
PGADMIN_PASSWORD=your_secure_password
```

> **Why 5434, not 5432?** If you already have Postgres installed natively (e.g. via the EDB installer or Homebrew), it's likely already bound to 5432 (and sometimes 5433 too). Mapping the container to a free host port avoids a conflict; Postgres still listens on 5432 *inside* the container, so container-to-container traffic is unaffected. Check with `lsof -nP -iTCP:5432-5434 -sTCP:LISTEN` before assuming a port is free.

Connect from the host (psql, DBeaver, SQLAlchemy, etc.) using:

```
host=localhost port=5434 dbname=medicare user=medicare_user password=your_secure_password
```

### 2 — Load the data

Put the CSV under `data/` (git-ignored; `docker-compose.yml` mounts `./data` read-only at `/data` in the container) and, from the repo root, run:

```bash
bash scripts/load_full_file.sh data/raw/your_file.csv
```

The script creates the tables if missing, **empties both tables**, loads the CSV into staging with `\copy`, and casts it into `medicare_provider_service`. Add `--drop-staging` at the end to free disk space once loaded. Then run `sql/02_exploration/01_quality_checks.sql` (row counts, grain, nulls, staging vs. slim row count) before the queries.

The full national file is ~9.8M rows (~1.5 GB CSV): allow several GB of Docker volume (more if you keep staging) and several minutes. For the 10K sample, `sql/01_setup/03_load_and_transform_sample.sql` still works as before.

### 3 — Python environment

```bash
pip install -r requirements.txt
jupyter lab
```

## Queries Index

| File | Description |
|---|---|
| sql/04_queries/query_1.sql | Top 15 specialties by record count |
| sql/04_queries/query_2.sql | HCPCS codes with >5,000 total services (SUM(tot_srvcs)) |
| sql/04_queries/query_3.sql | Compression ratio (allowed/submitted) by specialty |
| sql/04_queries/query_4.sql | Facility vs. non-facility split by state |
| sql/04_queries/query_5.sql | Top-3 highest-paying HCPCS codes per specialty (window function) |

### Bugs found and fixed during review (2026-09-09)

**query_2.sql**
- Was aggregating with `COUNT(*)` (row count) instead of `SUM(tot_srvcs)` (total services), and filtering `HAVING COUNT(*) > 50` instead of the required `> 5,000` — wrong metric and wrong threshold.
- Was grouping by `(hcpcs_cd, hcpcs_desc)`; changed to group by `hcpcs_cd` alone with `MAX(hcpcs_desc)` for a representative description, to avoid duplicate rows for the same code if the description ever varies.
- Note: with the corrected metric/threshold, this returns 72 rows on the 10K sample — more than the 3-20 rows the exercise sanity-check expects. Worth double-checking the exercise's expected range against this dataset size.

**query_3.sql**
- The spec asks for 3 columns using method (A), `AVG(allowed/submitted)`. The query computed 4 columns, mixing method (A) and method (B) `SUM(allowed)/SUM(submitted)`, and mislabeled them — it named the method (B) column `compression_ratio` and method (A) `collection_ratio`, backwards from what was asked. Reduced to the single, correctly-labeled `compression_ratio` column using method (A).
- `HAVING COUNT(*) > 100` excluded specialties with exactly 100 records; changed to `>= 100` per "at least 100".

**query_5.sql**
- Formula bug: computed `SUM(tot_srvcs) * AVG(avg_mdcr_pymt_amt)` instead of `SUM(tot_srvcs * avg_mdcr_pymt_amt)`. These are only equal when a group has a single row; `(provider_type, hcpcs_cd)` groups can span up to 62 distinct providers (NPIs) each with their own `avg_mdcr_pymt_amt`, so the two formulas diverged by as much as ~29% on some rows. Fixed to sum the per-row product before ranking.
- Missing `hcpcs_desc` column (spec asks for 5 columns, output only had 4).
- Switched `DENSE_RANK()` to `ROW_NUMBER()` so a tie for 3rd place can't return more than 3 rows per specialty (no ties occurred in this sample, but `ROW_NUMBER` guarantees it regardless).
- Dropped the redundant `SELECT DISTINCT` in the CTE — each `(provider_type, hcpcs_cd)` is already unique after the `GROUP BY`.

**query_1.sql / query_4.sql** — reviewed, no issues found; both match the spec as written. *(query_4 was later found to have a bug; see the follow-up review below.)*

### Follow-up review (2026-12)

**query_3.sql**
- The column `provider_count` was `COUNT(*)`, i.e. rows (provider x code x site), not distinct providers. Renamed to `n_records`.

**query_4.sql**
- `total_services`, `facility_services` and `non_facility_services` used `COUNT(*)`, the same class of bug fixed in query_2: they counted rows instead of services. Now `SUM(tot_srvcs)`, and `facility_ratio` is the share of services (not rows) in facility settings. Verified on test data that `total = facility + non_facility` for every state.

**Not yet verified on the real file:** these checks ran on a small synthetic file with the same schema. With ~9.8M rows, `query_2` filters almost nothing (nearly every code exceeds 5,000 services).

## Key Findings

<!-- TODO: fill in after analysis. -->

## Tech Stack

| Layer | Tool |
|---|---|
| Database | PostgreSQL 16 (Docker) |
| SQL client | psql / pgAdmin 4 |
| Notebooks | Jupyter Lab |
| Data wrangling | pandas, SQLAlchemy |
| Visualization | matplotlib |
| Version control | Git / GitHub |

## License

See [LICENSE](LICENSE).
