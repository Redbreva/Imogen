#!/bin/zsh
# Builds Imogen.app and packages it for a GitHub release:
#   dist/Imogen-v<version>-macOS-arm64.dmg, .zip and SHA256SUMS.txt
# Usage: ./package_release.sh 1.0
set -euo pipefail

cd "$(dirname "$0")"
VERSION="${1:-1.0}"
NAME="Imogen-v${VERSION}-macOS-arm64"

./bundle_app.sh

rm -rf dist
mkdir -p dist

ditto -c -k --norsrc --keepParent "Imogen.app" "dist/${NAME}.zip"

STAGE="$(mktemp -d)"
ditto --norsrc --noextattr "Imogen.app" "$STAGE/Imogen.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Imogen ${VERSION}" -srcfolder "$STAGE" -ov -format UDZO -fs HFS+ "dist/${NAME}.dmg" >/dev/null
rm -rf "$STAGE"

(cd dist && shasum -a 256 "${NAME}.dmg" "${NAME}.zip" > SHA256SUMS.txt)
ls -l dist
cat dist/SHA256SUMS.txt
