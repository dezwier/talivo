#!/usr/bin/env bash
#
# Restore the latest Railway DB dump to a temporary Postgres (Docker), export all
# tables to CSV so you can open them in Excel/Numbers/Sheets.
#
# Requires: Docker, pg_restore (PostgreSQL 17 client preferred).
# Output: backups/csv/<table>.csv
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BACKUP_DIR="${REPO_ROOT}/backups"
CSV_DIR="${BACKUP_DIR}/csv"
CONTAINER_NAME="archipelago_backup_export"
PORT=15432
MIN_DUMP_SIZE=50000

# Always create csv dir so it exists even when export fails
mkdir -p "$CSV_DIR"

# Prefer PostgreSQL 17 client
if [[ -d "/opt/homebrew/opt/postgresql@17/bin" ]]; then
  export PATH="/opt/homebrew/opt/postgresql@17/bin:$PATH"
fi

# Find latest valid dump (must be substantial, not 0-byte failed backup)
LATEST_DUMP=""
for f in "$BACKUP_DIR"/railway_backup_*.dump; do
  [[ -f "$f" ]] || continue
  SIZE=$(stat -f %z "$f" 2>/dev/null || stat -c %s "$f" 2>/dev/null)
  [[ "${SIZE:-0}" -gt "$MIN_DUMP_SIZE" ]] || continue
  if [[ -z "$LATEST_DUMP" ]] || [[ "$f" -nt "$LATEST_DUMP" ]]; then
    LATEST_DUMP="$f"
  fi
done

if [[ -z "$LATEST_DUMP" ]]; then
  echo "No valid DB dump found (need a dump larger than $MIN_DUMP_SIZE bytes). Run the backup script first with PostgreSQL 17 (e.g. PATH=\"/opt/homebrew/opt/postgresql@17/bin:\$PATH\" ./scripts/backup_db_railway.sh)." >&2
  echo "See $CSV_DIR/README.txt for how to export to CSV." >&2
  printf '%s\n' "To get table data as CSV:" "1. Install Docker." "2. Run a valid backup (Postgres 17): PATH=\"/opt/homebrew/opt/postgresql@17/bin:\$PATH\" ./scripts/backup_db_railway.sh" "3. Run: ./scripts/export_dump_to_csv.sh" "" "To list tables in a dump without Docker: pg_restore -l backups/railway_backup_<timestamp>.dump" > "$CSV_DIR/README.txt"
  exit 1
fi

if ! command -v docker >/dev/null 2>&1; then
  echo "Docker is required to export to CSV. Install Docker Desktop, then run: ./scripts/export_dump_to_csv.sh" >&2
  printf '%s\n' "CSV export requires Docker." "" "1. Install Docker Desktop from https://docker.com" "2. Run: ./scripts/export_dump_to_csv.sh" "" "Then open the .csv files in this folder with Excel or Numbers." > "$CSV_DIR/README.txt"
  exit 1
fi

# Remove leftover container from a previous run
docker rm -f "$CONTAINER_NAME" 2>/dev/null || true

echo "Starting temporary Postgres (port $PORT)..."
docker run -d --name "$CONTAINER_NAME" \
  -e POSTGRES_PASSWORD=p \
  -p "${PORT}:5432" \
  postgres:17 >/dev/null

# Wait for Postgres to be ready
for i in {1..30}; do
  if PGPASSWORD=p psql -h localhost -p "$PORT" -U postgres -d postgres -c "SELECT 1" >/dev/null 2>&1; then
    break
  fi
  [[ $i -eq 30 ]] && { echo "Postgres did not start in time." >&2; docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1; exit 1; }
  sleep 0.5
done

PGPASSWORD=p psql -h localhost -p "$PORT" -U postgres -d postgres -c "CREATE DATABASE restore_db;" 2>/dev/null || true

echo "Restoring dump: $LATEST_DUMP"
if ! PGPASSWORD=p pg_restore -h localhost -p "$PORT" -U postgres -d restore_db --no-owner --no-acl "$LATEST_DUMP"; then
  echo "Warning: pg_restore had errors (e.g. version mismatch). Exporting whatever was restored." >&2
fi

echo "Exporting tables to $CSV_DIR ..."
mkdir -p "$CSV_DIR"
TABLES=$(PGPASSWORD=p psql -h localhost -p "$PORT" -U postgres -d restore_db -t -A -c "SELECT tablename FROM pg_tables WHERE schemaname = 'public' ORDER BY tablename;")
for table in $TABLES; do
  [[ -z "$table" ]] && continue
  PGPASSWORD=p psql -h localhost -p "$PORT" -U postgres -d restore_db -c "\copy \"$table\" TO STDOUT WITH CSV HEADER" > "${CSV_DIR}/${table}.csv" 2>/dev/null && echo "  $table.csv" || true
done

docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1
rm -f "$CSV_DIR/README.txt" 2>/dev/null || true
echo "Done. CSVs in $CSV_DIR (open in Excel/Numbers/Sheets)."