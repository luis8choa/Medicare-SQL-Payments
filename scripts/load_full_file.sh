#!/usr/bin/env bash
# Load any CMS "by Provider and Service" CSV (including the full ~9.8M-row file)
# into the slim table, using the staging flow from sql/01_setup/.
#
# Usage:  bash scripts/load_full_file.sh data/raw/<file>.csv [--drop-staging]
# Run it from the repo root, with `docker compose up -d` already running.
# The CSV must be under data/ (docker-compose mounts ./data at /data in the container).
#
# WARNING: this EMPTIES both medicare_provider_service and the staging table first.
set -euo pipefail

CSV="${1:?Usage: $0 data/<path>/<file>.csv [--drop-staging]}"
DROP_STAGING="${2:-}"
case "$CSV" in
  data/*) ;;
  *) echo "The CSV must be inside data/ (mounted at /data in the container)." >&2; exit 1 ;;
esac
[ -f "$CSV" ] || { echo "File not found: $CSV" >&2; exit 1; }
[ -f sql/01_setup/01_create_table.sql ] || { echo "Run this from the repo root." >&2; exit 1; }

DB_USER="${POSTGRES_USER:-medicare_user}"
PSQL=(docker compose exec -T postgres psql -v ON_ERROR_STOP=1 -U "$DB_USER" -d medicare)

exists() {  # exists <table> -> prints t or f
  "${PSQL[@]}" -tA -c "SELECT to_regclass('public.$1') IS NOT NULL"
}

echo "1/4 Creating tables if missing..."
[ "$(exists medicare_provider_service)" = "t" ] || "${PSQL[@]}" < sql/01_setup/01_create_table.sql
[ "$(exists staging_medicare_provider_service)" = "t" ] || "${PSQL[@]}" < sql/01_setup/02_create_staging_table.sql

echo "2/4 Loading ${CSV} into staging (replaces existing rows)..."
"${PSQL[@]}" -c "TRUNCATE staging_medicare_provider_service" -c "TRUNCATE medicare_provider_service" \
             -c "\\copy staging_medicare_provider_service FROM '/data/${CSV#data/}' WITH (FORMAT csv, HEADER true)"

echo "3/4 Casting staging -> medicare_provider_service..."
"${PSQL[@]}" < sql/01_setup/04_transform_staging_to_slim.sql
"${PSQL[@]}" -c "ANALYZE medicare_provider_service"

if [ "$DROP_STAGING" = "--drop-staging" ]; then
  echo "4/4 Dropping staging table to free disk space..."
  "${PSQL[@]}" -c "DROP TABLE staging_medicare_provider_service"
else
  echo "4/4 Keeping staging table (re-run with --drop-staging to free disk space)."
fi
echo "Done. Next: run sql/02_exploration/01_quality_checks.sql"
