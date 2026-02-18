#!/usr/bin/env bash
#
# Backup Railway PostgreSQL database and assets (audio + images) volume to local.
# Requires: pg_dump (PostgreSQL client tools), DATABASE_URL in environment.
# Assets backup requires: Railway CLI (railway ssh) and ASSETS_PATH set (e.g. /data/assets).
#
# Usage:
#   # With Railway CLI (uses Railway's DATABASE_URL):
#   railway run ./scripts/backup_db_railway.sh
#
#   # Or set DATABASE_URL yourself (e.g. copy from Railway dashboard):
#   export DATABASE_URL='postgresql://...'
#   ./scripts/backup_db_railway.sh
#
#   # Optional: load from api/.env if present (DATABASE_URL, ASSETS_PATH)
#   set -a; [ -f api/.env ] && . api/.env; set +a
#   ./scripts/backup_db_railway.sh
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BACKUP_DIR="${REPO_ROOT}/backups"

# Prefer PostgreSQL 17 for pg_dump (Railway uses Postgres 17)
if [[ -d "/opt/homebrew/opt/postgresql@17/bin" ]]; then
  export PATH="/opt/homebrew/opt/postgresql@17/bin:$PATH"
fi

# Load DATABASE_URL and ASSETS_PATH from api/.env if not set (avoid sourcing whole file)
if [[ -f "$REPO_ROOT/api/.env" ]]; then
  if [[ -z "${DATABASE_URL:-}" ]]; then
    DATABASE_URL=$(grep -E '^DATABASE_URL=' "$REPO_ROOT/api/.env" | cut -d= -f2- | tr -d '\r' | sed -e "s/^['\"]//" -e "s/['\"]$//")
    export DATABASE_URL
  fi
  if [[ -z "${ASSETS_PATH:-}" ]]; then
    ASSETS_PATH=$(grep -E '^ASSETS_PATH=' "$REPO_ROOT/api/.env" | cut -d= -f2- | tr -d '\r' | sed -e "s/^['\"]//" -e "s/['\"]$//")
    export ASSETS_PATH
  fi
fi

if [[ -z "${DATABASE_URL:-}" ]]; then
  echo "Error: DATABASE_URL is not set." >&2
  echo "Set it in the environment or in api/.env, or run with: railway run $0" >&2
  exit 1
fi

# Ensure URL uses postgresql:// for pg_dump
DB_URL="$DATABASE_URL"
if [[ "$DB_URL" == postgres://* ]]; then
  DB_URL="postgresql://${DB_URL#postgres://}"
fi

mkdir -p "$BACKUP_DIR"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_FILE="${BACKUP_DIR}/railway_backup_${TIMESTAMP}.dump"

echo "Backing up Railway DB to $BACKUP_FILE ..."
if ! pg_dump "$DB_URL" -F c -f "$BACKUP_FILE" 2>&1; then
  echo "If you see 'server version mismatch', install Postgres 17: brew install postgresql@17" >&2
  rm -f "$BACKUP_FILE"
  exit 1
fi

echo "Done. Backup: $BACKUP_FILE"
echo "To restore DB: pg_restore -d \$DATABASE_URL -c $BACKUP_FILE  # -c = clean (drop) first"

# --- Assets backup (audio + images from Railway volume or local api/assets) ---
# Include service name in filename so web and worker backups don't overwrite (Railway: volumes are per service)
SERVICE_SUFFIX=""
if command -v railway >/dev/null 2>&1; then
  SVC=$(railway status 2>/dev/null | sed -n 's/.*[Ss]ervice[: ]*//p' | head -1 | tr -d '\r\n' | sed 's/[^a-zA-Z0-9_-]//g')
  [[ -n "$SVC" ]] && SERVICE_SUFFIX="_${SVC}"
fi
ASSETS_ARCHIVE="${BACKUP_DIR}/railway_assets${SERVICE_SUFFIX}_${TIMESTAMP}.tar.gz"
if [[ -n "${ASSETS_PATH:-}" ]] && [[ "$ASSETS_PATH" == /* ]]; then
  # Railway volume: stream tarball from server via railway ssh
  if command -v railway >/dev/null 2>&1; then
    ASSETS_BASE=$(dirname "$ASSETS_PATH")
    ASSETS_NAME=$(basename "$ASSETS_PATH")
    # Probe: can we reach the path on the server? (surfaces connection/path errors)
    PROBE_OUTPUT=$(railway ssh -- ls -la "$ASSETS_PATH" 2>&1); PROBE_EXIT=$?
    if [[ $PROBE_EXIT -ne 0 ]] || [[ "$PROBE_OUTPUT" == *"No such file"* ]] || [[ "$PROBE_OUTPUT" == *"cannot access"* ]]; then
      echo "Warning: Cannot list $ASSETS_PATH on Railway. Probe output:" >&2
      echo "$PROBE_OUTPUT" >&2
      echo "Skipping assets backup." >&2
    else
      echo "Backing up Railway assets (full: audio, images, users, concept images) to $ASSETS_ARCHIVE ..."
      # Tar entire assets dir: audio/, images/ (flags), users/, and *.jpg (concept images) in root
      # Base64 over the wire to avoid binary corruption (Railway ssh/websocket can mangle raw bytes)
      REMOTE_CMD="cd $ASSETS_BASE && tar czf - $ASSETS_NAME | cat | base64"
      if railway ssh -- sh -c "$REMOTE_CMD" 2>"${BACKUP_DIR}/.assets_backup_err" | base64 -d > "$ASSETS_ARCHIVE"; then
        # Check it's a real gzip (Railway sometimes prints errors to stdout)
        if [[ $(head -c 2 "$ASSETS_ARCHIVE" | xxd -p 2>/dev/null) == "1f8b" ]]; then
          echo "Done. Assets: $ASSETS_ARCHIVE"
        else
          echo "Warning: Output is not a valid tarball (Railway may have printed an error):" >&2
          head -c 500 "$ASSETS_ARCHIVE" 2>/dev/null | tr -d '\0' | head -20 >&2
          rm -f "$ASSETS_ARCHIVE"
        fi
        rm -f "${BACKUP_DIR}/.assets_backup_err"
      else
        echo "Warning: Railway assets backup failed. Error output:" >&2
        cat "${BACKUP_DIR}/.assets_backup_err" 2>/dev/null >&2 || true
        # If archive exists but is small, it might be an error message on stdout
        if [[ -f "$ASSETS_ARCHIVE" ]] && [[ $(stat -f %z "$ASSETS_ARCHIVE" 2>/dev/null || stat -c %s "$ASSETS_ARCHIVE" 2>/dev/null) -lt 1000 ]]; then
          echo "Stdout (may be error):" >&2
          cat "$ASSETS_ARCHIVE" | tr -d '\0' >&2
        fi
        rm -f "${BACKUP_DIR}/.assets_backup_err" "$ASSETS_ARCHIVE"
        echo "Tip: run from a linked Railway project (railway link), ensure the service is running, and ASSETS_PATH on Railway matches (e.g. /data/assets)." >&2
      fi
    fi
  else
    echo "Skipping assets backup: Railway CLI not found. Install with: npm i -g @railway/cli" >&2
  fi
elif [[ -d "$REPO_ROOT/api/assets" ]]; then
  # Local fallback: tar full api/assets
  echo "Backing up local api/assets to $ASSETS_ARCHIVE ..."
  (cd "$REPO_ROOT/api" && tar czf "$ASSETS_ARCHIVE" assets 2>/dev/null) || true
  if [[ -f "$ASSETS_ARCHIVE" ]]; then
    echo "Done. Assets: $ASSETS_ARCHIVE"
  else
    rm -f "$ASSETS_ARCHIVE"
  fi
fi
