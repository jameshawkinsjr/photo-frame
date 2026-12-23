#!/bin/sh
# Runs the unit tests for the logic in PhotoFrameCore (nothing here draws a window).
set -eu
cd "$(dirname "$0")/.."
swift test
