#!/usr/bin/env bash
#
# Run image_prefill on Railway where ASSETS_PATH (/data/assets) is mounted.
# Requires: railway CLI, railway link to the service with the assets volume (usually Web/API).
#
# Usage (from repo root):
#   ./scripts/run_image_prefill_on_railway.sh --dry-run --max-items 20
#   RAILWAY_ASSETS_SERVICE=Web ./scripts/run_image_prefill_on_railway.sh --max-items 50
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

if ! command -v railway >/dev/null 2>&1; then
  echo "Error: railway CLI not found. Install: https://docs.railway.com/guides/cli" >&2
  exit 1
fi

SSH_ARGS=(ssh)
if [[ -n "${RAILWAY_ASSETS_SERVICE:-}" ]]; then
  SSH_ARGS+=(-s "$RAILWAY_ASSETS_SERVICE")
fi

# shellcheck disable=SC2016
REMOTE_CMD='cd /app && exec python -m app.crons.jobs.image_prefill "$@"'
exec railway "${SSH_ARGS[@]}" -- sh -c "$REMOTE_CMD" _ "$@"
