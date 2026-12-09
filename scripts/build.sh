#!/bin/bash
# Builds AIBar.app into ./build. Usage: scripts/build.sh [--install] [--run]
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/AIBar.app"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/AIBar"

if [ ! -f Resources/AppIcon.icns ]; then
  swift scripts/make_icon.swift Resources/AppIcon.icns
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/AIBar"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
xattr -cr "$APP"
codesign --force --sign - --timestamp=none "$APP"
echo "Built $APP"

for arg in "$@"; do
  case "$arg" in
    --install)
      pkill -x AIBar 2>/dev/null || true
      rm -rf /Applications/AIBar.app
      cp -R "$APP" /Applications/
      APP="/Applications/AIBar.app"
      echo "Installed to $APP" ;;
    --run)
      pkill -x AIBar 2>/dev/null || true
      sleep 0.3
      open "$APP" ;;
  esac
done
