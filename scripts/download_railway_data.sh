#!/usr/bin/env bash
#
# One script: get all Railway data. DB → .dump + CSV; assets → .tar.gz + extracted.
# Needs: psql/pg_dump (Postgres 17), railway CLI, api/.env with DATABASE_URL and ASSETS_PATH.
# No Docker.
#
# From repo root: ./scripts/download_railway_data.sh
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BACKUP_DIR="${REPO_ROOT}/backups"
CSV_DIR="${BACKUP_DIR}/csv"
EXTRACT_DIR="${BACKUP_DIR}/extracted_assets"

# Postgres 17 (Railway uses 17)
[[ -d "/opt/homebrew/opt/postgresql@17/bin" ]] && export PATH="/opt/homebrew/opt/postgresql@17/bin:$PATH"

# Load from api/.env
if [[ -f "$REPO_ROOT/api/.env" ]]; then
  export DATABASE_URL=$(grep -E '^DATABASE_URL=' "$REPO_ROOT/api/.env" | cut -d= -f2- | tr -d '\r' | sed -e "s/^['\"]//" -e "s/['\"]$//")
  export ASSETS_PATH=$(grep -E '^ASSETS_PATH=' "$REPO_ROOT/api/.env" | cut -d= -f2- | tr -d '\r' | sed -e "s/^['\"]//" -e "s/['\"]$//")
fi

[[ -z "${DATABASE_URL:-}" ]] && { echo "Error: DATABASE_URL not set (api/.env)." >&2; exit 1; }

DB_URL="$DATABASE_URL"
[[ "$DB_URL" == postgres://* ]] && DB_URL="postgresql://${DB_URL#postgres://}"

mkdir -p "$BACKUP_DIR" "$CSV_DIR" "$EXTRACT_DIR"
TS=$(date +%Y%m%d_%H%M%S)

# 1. DB backup
echo "=== DB backup ==="
DUMP_FILE="${BACKUP_DIR}/railway_backup_${TS}.dump"
pg_dump "$DB_URL" -F c -f "$DUMP_FILE" && echo "  → $DUMP_FILE" || { echo "  (pg_dump failed; need Postgres 17 client)" >&2; rm -f "$DUMP_FILE"; }

# 2. CSV from live DB (no Docker)
echo "=== Export tables to CSV ==="
TABLES=$(psql "$DB_URL" -t -A -c "SELECT tablename FROM pg_tables WHERE schemaname = 'public' ORDER BY tablename;" 2>/dev/null) || true
for t in $TABLES; do
  [[ -z "$t" ]] && continue
  psql "$DB_URL" -c "\copy \"$t\" TO STDOUT WITH CSV HEADER" > "${CSV_DIR}/${t}.csv" 2>/dev/null && echo "  → ${t}.csv" || true
done

# 3. Assets from Railway (railway link to FastAPI backend or Worker)
echo "=== Assets backup ==="
ASSETS_FILE="${BACKUP_DIR}/railway_assets_${TS}.tar.gz"
if [[ -n "${ASSETS_PATH:-}" ]] && [[ "$ASSETS_PATH" == /* ]] && command -v railway >/dev/null 2>&1; then
  # Show what's on the server: does the path exist? what's in it?
  echo "  Listing $ASSETS_PATH on current service (railway link):"
  railway ssh -- ls -la "$ASSETS_PATH" 2>&1 | sed 's/^/    /' || true
  echo "  Counts (concept .jpg in root, .mp3 in audio/):"
  railway ssh -- sh -c "find $ASSETS_PATH -maxdepth 1 -name '*.jpg' 2>/dev/null | wc -l; find $ASSETS_PATH/audio -name '*.mp3' 2>/dev/null | wc -l" 2>&1 | sed 's/^/    /' || true

  BASE=$(dirname "$ASSETS_PATH")
  NAME=$(basename "$ASSETS_PATH")
  # Try raw stream first (no base64)
  railway ssh -- sh -c "cd $BASE && tar czf - $NAME | cat" 2>/dev/null > "$ASSETS_FILE" || true
  if [[ $(head -c 2 "$ASSETS_FILE" 2>/dev/null | xxd -p) != "1f8b" ]]; then
    railway ssh -- sh -c "cd $BASE && tar czf - $NAME | cat | base64" 2>/dev/null | base64 -d > "$ASSETS_FILE" 2>/dev/null || true
  fi
  if [[ $(head -c 2 "$ASSETS_FILE" 2>/dev/null | xxd -p) != "1f8b" ]]; then
    rm -f "$ASSETS_FILE"
  elif ! gzip -t "$ASSETS_FILE" 2>/dev/null; then
    # Single stream truncated; try chunked download (create archive on server, split, download each chunk)
    echo "  Single stream truncated. Trying chunked download..."
    rm -f "$ASSETS_FILE"
    CHUNK_DIR="${BACKUP_DIR}/.chunks_${TS}"
    mkdir -p "$CHUNK_DIR"
    # Step 1: create archive and split on server (no pipeline — can take several minutes)
    echo "  Creating archive on server (may take a few minutes)..."
    BACKUP_TMP_PATH="$BASE/.backup_tmp"
    # Use 1MB chunks so each railway ssh cat stays under typical stream limits (avoids truncation)
    CHUNK_BYTES=1048576
    if ! railway ssh -- sh -c "cd $BASE && mkdir -p .backup_tmp && tar czf .backup_tmp/assets.tar.gz $NAME && split -b $CHUNK_BYTES .backup_tmp/assets.tar.gz .backup_tmp/chunk." 2>/dev/null; then
      echo "  Chunked: failed to create archive on server." >&2
      [[ -n "$BACKUP_TMP_PATH" ]] && railway ssh -- env D="$BACKUP_TMP_PATH" sh -c 'rm -rf "$D"' 2>/dev/null || true
      rm -rf "$CHUNK_DIR"
    else
      # Step 2: list chunks one per line (for-loop is portable; no ls -1 or find -maxdepth)
      CHUNK_LIST=()
      while read -r line; do
        F=$(echo "$line" | tr -d '\r')
        [[ -z "$F" ]] && continue
        CHUNK_LIST+=( "$(basename "$F")" )
      done < <(railway ssh -- sh -c "cd $BASE && for f in .backup_tmp/chunk.*; do [ -f \"\$f\" ] && echo \"\$f\"; done | sort" 2>/dev/null)
      N=${#CHUNK_LIST[@]}
      if [[ "$N" -eq 0 ]]; then
        echo "  Chunked: no chunks found on server." >&2
      else
        echo "  Downloading $N chunks..."
        for i in "${!CHUNK_LIST[@]}"; do
          B="${CHUNK_LIST[$i]}"
          railway ssh -- sh -c "cat $BASE/.backup_tmp/$B" 2>/dev/null > "${CHUNK_DIR}/${B}" || true
          printf "\r  Downloaded chunk %d/%d" "$((i+1))" "$N" >&2
        done
        echo "" >&2
      fi
      [[ -n "$BACKUP_TMP_PATH" ]] && railway ssh -- env D="$BACKUP_TMP_PATH" sh -c 'rm -rf "$D"' 2>/dev/null || true
      if [[ -n "$(ls -A "$CHUNK_DIR" 2>/dev/null)" ]]; then
        : > "$ASSETS_FILE"
        for B in "${CHUNK_LIST[@]}"; do
          [[ -f "${CHUNK_DIR}/${B}" ]] && cat "${CHUNK_DIR}/${B}" >> "$ASSETS_FILE"
        done
        rm -rf "$CHUNK_DIR"
        if gzip -t "$ASSETS_FILE" 2>/dev/null; then
          echo "  → $ASSETS_FILE (chunked download)"
        else
          rm -f "$ASSETS_FILE"
        fi
      else
        rm -rf "$CHUNK_DIR"
      fi
    fi
  else
    echo "  → $ASSETS_FILE"
  fi

  echo ""
  echo "  If both services show 0 jpgs and 0 audio: add a VOLUME at /data to Web and Worker in Railway,"
  echo "  set ASSETS_PATH=/data/assets, redeploy."
  echo ""
fi

# 4. Extract the LARGEST valid assets archive (the one with all images/audio), not just newest
echo "=== Extract assets ==="
BEST_ARCHIVE=""
BEST_SIZE=0
for f in "$BACKUP_DIR"/railway_assets*.tar.gz; do
  [[ -f "$f" ]] || continue
  SIZE=$(stat -f %z "$f" 2>/dev/null || stat -c %s "$f" 2>/dev/null)
  [[ "${SIZE:-0}" -gt 0 ]] || continue
  gzip -t "$f" 2>/dev/null || continue
  if [[ "${SIZE:-0}" -gt "${BEST_SIZE:-0}" ]]; then
    BEST_ARCHIVE="$f"
    BEST_SIZE="$SIZE"
  fi
done

if [[ -n "$BEST_ARCHIVE" ]]; then
  rm -rf "$EXTRACT_DIR"
  mkdir -p "$EXTRACT_DIR"
  tar xzf "$BEST_ARCHIVE" -C "$EXTRACT_DIR"
  JPG_CNT=$(find "$EXTRACT_DIR" -maxdepth 2 -name "*.jpg" 2>/dev/null | wc -l | tr -d ' ')
  MP3_CNT=$(find "$EXTRACT_DIR" -path "*/audio/*.mp3" 2>/dev/null | wc -l | tr -d ' ')
  echo "  → $(basename "$BEST_ARCHIVE") → extracted_assets/ ($JPG_CNT images, $MP3_CNT audio)"
  ASSETS_OPEN="$EXTRACT_DIR/assets"
  [[ -d "$ASSETS_OPEN" ]] || ASSETS_OPEN="$EXTRACT_DIR"
  if [[ "$JPG_CNT" -eq 0 ]] && [[ "$MP3_CNT" -eq 0 ]]; then
    echo "  Warning: no images/audio in archive. The full backup may have been corrupted; try running the script again." >&2
  fi
else
  ASSETS_OPEN="$BACKUP_DIR"
  echo "  No valid archive found to extract." >&2
fi

echo "=== Open folder ==="
open "$BACKUP_DIR"
[[ -d "$ASSETS_OPEN" ]] && open "$ASSETS_OPEN"

echo ""
echo "Done. In $BACKUP_DIR:"
echo "  csv/                    → .csv tables (Excel/Numbers)"
echo "  extracted_assets/assets/ → concept images (*.jpg) and audio/*.mp3"
echo "  *.dump                  → full DB backup"