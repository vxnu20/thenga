#!/bin/zsh
# Builds build/Thenga.app (release, ad-hoc signed). Usage: scripts/build_app.sh [--install]
set -euo pipefail
ROOT=${0:A:h:h}
cd "$ROOT"
# Use full Xcode (needed for SwiftUI macros) even if command line tools are the active developer dir.
[[ -d /Applications/Xcode.app ]] && export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}

[[ -f Resources/thenga.db ]] || scripts/build_db.sh

swift build -c release --arch arm64
BIN=$(swift build -c release --arch arm64 --show-bin-path)/Thenga

APP=build/Thenga.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Thenga"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/thenga.db "$APP/Contents/Resources/"
cp Assets/MenuBarIcon.imageset/menubar.png    "$APP/Contents/Resources/MenuBarIcon.png"
cp Assets/MenuBarIcon.imageset/menubar@2x.png "$APP/Contents/Resources/MenuBarIcon@2x.png"

ICONSET=build/AppIcon.iconset
rm -rf "$ICONSET"; mkdir -p "$ICONSET"
cp Assets/AppIcon.appiconset/icon_*.png "$ICONSET/"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"

codesign --force --sign - --timestamp=none "$APP"
echo "Built $APP"

if [[ ${1:-} == --install ]]; then
  pkill -x Thenga 2>/dev/null || true
  rm -rf /Applications/Thenga.app
  cp -R "$APP" /Applications/
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/Thenga.app
  /System/Library/CoreServices/pbs -update 2>/dev/null || true
  echo "Installed to /Applications/Thenga.app"
fi
