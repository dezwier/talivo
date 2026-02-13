#!/bin/sh
# Populate assets/config/api_key.txt before flutter run.
# Sources (in order): API_CLIENT_KEY env var, then api_key_dart_defines.json.
# Run from app/ directory.

CONFIG_DIR="assets/config"
TARGET="$CONFIG_DIR/api_key.txt"
JSON="api_key_dart_defines.json"

mkdir -p "$CONFIG_DIR"

# Prefer env var (so you can export in .zshrc and run ./run_with_api_key.sh)
KEY="${API_CLIENT_KEY:-}"
if [ -z "$KEY" ] && [ -f "$JSON" ]; then
  # Fall back to JSON
  KEY=$(sed -n 's/.*"API_CLIENT_KEY"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$JSON" 2>/dev/null | tr -d '\n\r')
fi
if [ -n "$KEY" ]; then
  printf '%s' "$KEY" > "$TARGET"
else
  printf '' > "$TARGET"
fi
