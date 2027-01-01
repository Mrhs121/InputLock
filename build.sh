#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="InputLock.app"
APP_DIR="$DIR/$APP_NAME"
MACOS_DIR="$APP_DIR/Contents/MacOS"
RESOURCES_DIR="$APP_DIR/Contents/Resources"
ASSETS_DIR="$DIR/Assets"

MODULE_CACHE="$DIR/.module-cache"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR" "$ASSETS_DIR" "$MODULE_CACHE"

# Generate AppIcon.icns if needed
if [ ! -f "$ASSETS_DIR/AppIcon-1024.png" ]; then
  swift -module-cache-path "$MODULE_CACHE" "$DIR/generate_icon.swift" "$ASSETS_DIR/AppIcon-1024.png"
fi

if [ ! -f "$ASSETS_DIR/AppIcon.icns" ]; then
  ICONSET_DIR="$ASSETS_DIR/AppIcon.iconset"
  rm -rf "$ICONSET_DIR"
  mkdir -p "$ICONSET_DIR"
  for sz in 16 32 128 256 512; do
    sips -z $sz $sz "$ASSETS_DIR/AppIcon-1024.png" --out "$ICONSET_DIR/icon_${sz}x${sz}.png" >/dev/null
    sz2=$((sz * 2))
    sips -z $sz2 $sz2 "$ASSETS_DIR/AppIcon-1024.png" --out "$ICONSET_DIR/icon_${sz}x${sz}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET_DIR" -o "$ASSETS_DIR/AppIcon.icns"
  rm -rf "$ICONSET_DIR"
fi

swiftc \
  -O \
  -module-cache-path "$MODULE_CACHE" \
  -target arm64-apple-macosx13.0 \
  -framework AppKit \
  -framework SwiftUI \
  -framework Carbon \
  -framework ServiceManagement \
  -framework ApplicationServices \
  -framework IOKit \
  "$DIR/Sources/InputSourceManager.swift" \
  "$DIR/Sources/ShiftCapsLockManager.swift" \
  "$DIR/Sources/PopoverView.swift" \
  "$DIR/Sources/AppDelegate.swift" \
  "$DIR/Sources/main.swift" \
  -o "$MACOS_DIR/InputLock"

cp "$DIR/Info.plist" "$APP_DIR/Contents/Info.plist"
cp "$ASSETS_DIR/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"

codesign --force --deep --sign - "$APP_DIR"
touch "$APP_DIR"

echo "Built successfully: $APP_DIR"
