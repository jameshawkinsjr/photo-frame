#!/bin/sh
# Runs the unit tests for the logic in PhotoFrameCore (nothing here draws a window).
set -eu
cd "$(dirname "$0")/.."
swift test
# The store script must refuse to run without its signing identities, before it builds anything.
if env -u APP_SIGN_IDENTITY -u INSTALLER_SIGN_IDENTITY scripts/store.sh >/dev/null 2>&1; then
    echo "store.sh ran without its signing identities" >&2
    exit 1
fi
