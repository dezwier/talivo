#!/bin/sh
# Write API_CLIENT_KEY from env to assets/config/api_key.txt.
# Run from app/ with .env already loaded (use ./run or ./build_play).

CONFIG_DIR="assets/config"
TARGET="$CONFIG_DIR/api_key.txt"
mkdir -p "$CONFIG_DIR"
KEY="${API_CLIENT_KEY:-}"
if [ -n "$KEY" ]; then
  printf '%s' "$KEY" > "$TARGET"
else
  printf '' > "$TARGET"
fi
