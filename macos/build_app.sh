#!/bin/bash
# Package macos/dist/奶蛙光标.app and macos/dist/NaiwaCursor-mac.zip (the release download).
# Run after build_tool.sh / build_cape.py. Needs only the tools that ship with macOS.
set -euo pipefail
cd "$(dirname "$0")"
VERSION="${1:-1.0.0}"
APP="dist/奶蛙光标.app"
rm -rf dist && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp naiwa-cursor "$APP/Contents/MacOS/naiwa-cursor"
cp Naiwa.cape "$APP/Contents/Resources/Naiwa.cape"

ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s ../cursor_assets/masters/normal_select.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) ../cursor_assets/masters/normal_select.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>com.naiwa.cursor.app</string>
  <key>CFBundleName</key><string>奶蛙光标</string>
  <key>CFBundleDisplayName</key><string>奶蛙光标</string>
  <key>CFBundleExecutable</key><string>naiwa-cursor</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP"
(cd dist && ditto -c -k --keepParent "奶蛙光标.app" NaiwaCursor-mac.zip)
ls -la dist
