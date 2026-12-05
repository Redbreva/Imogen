#!/bin/sh
# Runs the Swift tests, building outside iCloud Drive in ~/Developer/Builds/Imogen/.build.
cd "$(dirname "$0")" || exit 1
exec swift test --scratch-path "${IMOGEN_BUILD_DIR:-$HOME/Developer/Builds/Imogen}/.build" "$@"
