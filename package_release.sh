#!/bin/zsh
# Builds Imogen.app and packages it for a GitHub release:
#   ~/Developer/Builds/Imogen/dist/Imogen-v<version>-macOS-arm64.dmg, .zip and SHA256SUMS-v<version>.txt
# Usage: ./package_release.sh 2.0
# Outside iCloud Drive (IMOGEN_BUILD_DIR to change it), as bundle_app.sh builds.
set -euo pipefail

cd "$(dirname "$0")"
VERSION="${1:-2.0}"
NAME="Imogen-v${VERSION}-macOS-arm64"
BUILD_DIR="${IMOGEN_BUILD_DIR:-$HOME/Developer/Builds/Imogen}"
DIST="$BUILD_DIR/dist"
APP="$BUILD_DIR/Imogen.app"

./bundle_app.sh

mkdir -p "$DIST"
rm -f "$DIST/${NAME}.zip" "$DIST/${NAME}.dmg" "$DIST/SHA256SUMS-v${VERSION}.txt"

(cd "$BUILD_DIR" && ditto -c -k --norsrc --keepParent "Imogen.app" "$DIST/${NAME}.zip")

STAGE="$(mktemp -d)"
ditto --norsrc --noextattr "$APP" "$STAGE/Imogen.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Imogen ${VERSION}" -srcfolder "$STAGE" -ov -format UDZO -fs HFS+ "$DIST/${NAME}.dmg" >/dev/null
rm -rf "$STAGE"

(cd "$DIST" && shasum -a 256 "${NAME}.dmg" "${NAME}.zip" > "SHA256SUMS-v${VERSION}.txt")
ls -l "$DIST"
cat "$DIST/SHA256SUMS-v${VERSION}.txt"
