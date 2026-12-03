#!/bin/sh
# Builds "WiFi Doctor.app" into ./build using only the Swift command-line tools (no Xcode).
set -eu

cd "$(dirname "$0")/.."
VERSION="0.2.0"
APP="build/WiFi Doctor.app"

swift run -c release core-checks
# Universal binary: Apple silicon and Intel.
swift build -c release --product WiFiDoctor
swift build -c release --product WiFiDoctor --triple x86_64-apple-macosx14.0 --scratch-path .build-x86

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create .build/release/WiFiDoctor .build-x86/release/WiFiDoctor -output "$APP/Contents/MacOS/WiFiDoctor"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>WiFi Doctor</string>
  <key>CFBundleDisplayName</key><string>WiFi Doctor</string>
  <key>CFBundleIdentifier</key><string>app.wifidoctor.WiFiDoctor</string>
  <key>CFBundleExecutable</key><string>WiFiDoctor</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>NSHumanReadableCopyright</key><string>Apache License 2.0</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSLocationUsageDescription</key>
  <string>macOS only shows Wi-Fi network names to apps with location permission. WiFi Doctor uses the names to tell your own router and mesh units apart from neighbours. It never reads your location.</string>
  <key>NSLocationWhenInUseUsageDescription</key>
  <string>macOS only shows Wi-Fi network names to apps with location permission. WiFi Doctor uses the names to tell your own router and mesh units apart from neighbours. It never reads your location.</string>
</dict>
</plist>
PLIST

# Ad-hoc signature: enough to run on this Mac. Sharing with others needs a
# Developer ID signature and notarization (see README).
codesign --force --sign - "$APP"
echo "Built $APP"

# --zip: also package it for a GitHub release.
if [ "${1:-}" = "--zip" ]; then
  ZIP="build/WiFi-Doctor-${VERSION}.zip"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  cp "$ZIP" build/WiFi-Doctor.zip
  echo "Packaged $ZIP and build/WiFi-Doctor.zip"
fi
