#!/bin/sh
# Run Flutter with API key (required for production API).
# Usage: ./run_with_api_key.sh [flutter run args...]
# e.g. ./run_with_api_key.sh -d <device_id>
#      ./run_with_api_key.sh --release -d <device_id>
# Key from: API_CLIENT_KEY env var, or api_key_dart_defines.json.
# For Google sign-in on Android: set GOOGLE_WEB_CLIENT_ID (env or api_key_dart_defines.json).
# See docs/development.md "Running with API key" for full details.

cd "$(dirname "$0")"
./tool/prepare_api_key.sh

# Pass GOOGLE_WEB_CLIENT_ID for Google sign-in on Android/iOS (from env or api_key_dart_defines.json)
GOOGLE_ID="${GOOGLE_WEB_CLIENT_ID:-}"
if [ -z "$GOOGLE_ID" ] && [ -f api_key_dart_defines.json ]; then
  GOOGLE_ID=$(sed -n 's/.*"GOOGLE_WEB_CLIENT_ID"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' api_key_dart_defines.json 2>/dev/null | tr -d '\n\r')
fi
if [ -n "$GOOGLE_ID" ]; then
  exec flutter run --dart-define=GOOGLE_WEB_CLIENT_ID="$GOOGLE_ID" "$@"
else
  exec flutter run "$@"
fi
