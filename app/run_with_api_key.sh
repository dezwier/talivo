#!/bin/sh
# Run Flutter with API key (required for production API).
# Usage: ./run_with_api_key.sh [flutter run args...]
# e.g. ./run_with_api_key.sh -d <device_id>
#      ./run_with_api_key.sh --release -d <device_id>
# Key from: API_CLIENT_KEY env var, or api_key_dart_defines.json.
# See docs/development.md "Running with API key" for full details.

cd "$(dirname "$0")"
./tool/prepare_api_key.sh
exec flutter run "$@"
