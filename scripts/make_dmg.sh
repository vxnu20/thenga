#!/bin/zsh
# Builds Thenga.app and packages it as build/Thenga-<version>.dmg
# (the dictionary database is inside the app bundle, so nothing else is needed).
# Usage: scripts/make_dmg.sh
set -euo pipefail
ROOT=${0:A:h:h}
cd "$ROOT"

scripts/build_app.sh
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" build/Thenga.app/Contents/Info.plist)
DMG=build/Thenga-$VERSION.dmg
STAGE=build/dmg

rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R build/Thenga.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"   # drag-to-install shortcut

hdiutil create -volname "Thenga" -srcfolder "$STAGE" -ov -format UDZO -fs HFS+ "$DMG" >/dev/null
rm -rf "$STAGE"
echo "Created $DMG ($(du -h "$DMG" | cut -f1))"
