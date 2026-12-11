#!/bin/bash
# 배포용 build/MacIme.dmg 를 만든다. (앱 + Applications 바로가기)
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build.sh

STAGE="build/dmg"
DMG="build/MacIme.dmg"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R build/MacIme.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"

hdiutil create -volname "MacIme" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"
echo "Created $DMG"
