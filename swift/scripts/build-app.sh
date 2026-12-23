#!/bin/sh
#
# Builds "Photo Frame.app" into swift/build: a release binary, the Info.plist and icon, signed with the
# sandbox entitlements and the hardened runtime. Signed ad hoc here; the App Store build needs the
# distribution identity, which is not set up on this Mac yet.
#
#   swift/scripts/build-app.sh

set -eu
cd "$(dirname "$0")/.."

swift build -c release
BIN="$(swift build -c release --show-bin-path)"
APP="build/Photo Frame.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/PhotoFrame" "$APP/Contents/MacOS/PhotoFrame"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/PhotoFrame.icns "$APP/Contents/Resources/PhotoFrame.icns"

codesign --force --options runtime --entitlements Resources/PhotoFrame.entitlements --sign - "$APP"
codesign --verify --strict --verbose=2 "$APP"
echo "$APP"
