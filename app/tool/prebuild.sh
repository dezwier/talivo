#!/bin/sh
# Runs before every build of learnfromdata shared/deploy (`make phone`, `make ios`, `make android`, CI releases).
set -e
cd "$(dirname "$0")/.."

# AGP 8+: flutter_app_badger's plugin manifest still has the deprecated `package` attribute.
BADGER_MANIFEST="$HOME/.pub-cache/hosted/pub.dev/flutter_app_badger-1.5.0/android/src/main/AndroidManifest.xml"
if [ -f "$BADGER_MANIFEST" ]; then
  perl -0777 -i -pe 's/<manifest\b([^>]*?)\s+package="[^"]*"([^>]*?)>/<manifest$1$2>/g' "$BADGER_MANIFEST"
fi
