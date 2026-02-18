#!/usr/bin/env bash
#
# Run full Railway backup (DB + assets), then extract the assets archive
# and open the audio and images folders in Finder.
#
# Usage (from repo root):
#   ./scripts/backup_railway_and_open_assets.sh
#
# Uses api/.env for DATABASE_URL and ASSETS_PATH. Prefer PostgreSQL 17 for pg_dump:
#   PATH="/opt/homebrew/opt/postgresql@17/bin:$PATH" ./scripts/backup_railway_and_open_assets.sh
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BACKUP_DIR="${REPO_ROOT}/backups"
EXTRACT_DIR="${BACKUP_DIR}/extracted_assets"

# 1. Run backup (DB + assets)
echo "=== Running Railway backup (DB + assets) ==="
"$SCRIPT_DIR/backup_db_railway.sh"

# 2. Find the latest assets archive (skip empty 0-byte files)
LATEST_ARCHIVE=""
for f in "$BACKUP_DIR"/railway_assets_*.tar.gz; do
  [[ -f "$f" ]] || continue
  [[ $(stat -f %z "$f" 2>/dev/null || stat -c %s "$f" 2>/dev/null) -gt 0 ]] || continue
  if [[ -z "$LATEST_ARCHIVE" ]] || [[ "$f" -nt "$LATEST_ARCHIVE" ]]; then
    LATEST_ARCHIVE="$f"
  fi
done

if [[ -z "$LATEST_ARCHIVE" ]]; then
  echo "No non-empty assets archive found. Skipping extract and open." >&2
  exit 0
fi

# 3. Verify archive
echo "=== Verifying archive: $LATEST_ARCHIVE ==="
if ! gzip -t "$LATEST_ARCHIVE" 2>/dev/null; then
  echo "Warning: Archive failed verification (gzip -t). It may be corrupted. Re-run the backup." >&2
  exit 1
fi

# 4. Extract
echo "=== Extracting to $EXTRACT_DIR ==="
rm -rf "$EXTRACT_DIR"
mkdir -p "$EXTRACT_DIR"
tar xzf "$LATEST_ARCHIVE" -C "$EXTRACT_DIR"

# 5. Open audio and images in Finder
AUDIO_DIR="${EXTRACT_DIR}/assets/audio"
IMAGES_DIR="${EXTRACT_DIR}/assets/images"
if [[ -d "$AUDIO_DIR" ]]; then
  echo "Opening: $AUDIO_DIR"
  open "$AUDIO_DIR"
fi
if [[ -d "$IMAGES_DIR" ]]; then
  echo "Opening: $IMAGES_DIR"
  open "$IMAGES_DIR"
fi

echo "Done. Backup in $BACKUP_DIR; assets extracted in $EXTRACT_DIR."
