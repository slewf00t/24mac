#!/bin/bash
# Builds 24mac.app from main.swift (+ AppIcon.icns) into the kit folder given as $1.
# Needs only Apple's Command Line Tools (swiftc). Usage: ./build-app.sh <24mac kit folder>
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KIT="${1:?usage: build-app.sh <kit folder>}"
VER="$(cat "$KIT/VERSION" 2>/dev/null || echo 0.1)"
APP="$KIT/24mac.app"
TMP="$(mktemp -d)"
swiftc -O -parse-as-library -swift-version 5 -target arm64-apple-macos14.0 \
  "$HERE/main.swift" -o "$TMP/24mac"
rm -rf "${APP:?}"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
mv "$TMP/24mac" "$APP/Contents/MacOS/24mac"
cp "$HERE/ChristmasRink.png" "$APP/Contents/Resources/"
cp "$HERE/Immersive-3rd-Person.png" "$APP/Contents/Resources/"
cp "$HERE/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "$HERE/CHANGELOG.txt" "$APP/Contents/Resources/CHANGELOG.txt"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key><string>24mac</string>
	<key>CFBundleIconFile</key><string>AppIcon</string>
	<key>CFBundleIdentifier</key><string>local.24mac.launcher</string>
	<key>CFBundleName</key><string>24mac</string>
	<key>CFBundleDisplayName</key><string>24mac</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>$VER</string>
	<key>CFBundleVersion</key><string>$VER</string>
	<key>LSMinimumSystemVersion</key><string>14.0</string>
	<key>LSApplicationCategoryType</key><string>public.app-category.sports-games</string>
	<key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF
rmdir "$TMP"
codesign --force -s - "$APP"
codesign -v "$APP"
echo "built $APP"
