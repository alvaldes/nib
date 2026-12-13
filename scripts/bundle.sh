#!/usr/bin/env bash
# Builds Nib.app (release), signs it, and optionally installs it to /Applications.
#
#   scripts/bundle.sh            # → .build/Nib.app
#   scripts/bundle.sh --install  # also copies to /Applications and relaunches
#
# Signing identity: $NIB_SIGN_IDENTITY, else the first "Apple Development" identity,
# else ad-hoc. A stable identity keeps Accessibility / Input Monitoring grants
# valid across rebuilds; ad-hoc signatures require granting them again.
set -euo pipefail

cd "$(dirname "$0")/.."
VERSION="0.1.0"
BUNDLE_ID="com.alvaldes.Nib"
APP=".build/Nib.app"

swift build -c release --product Nib
BIN="$(swift build -c release --show-bin-path)/Nib"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Nib"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Nib</string>
    <key>CFBundleDisplayName</key><string>Nib</string>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
    <key>CFBundleExecutable</key><string>Nib</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>${VERSION}</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHumanReadableCopyright</key><string>Driver for LetSketch tablets.</string>
</dict>
</plist>
PLIST

IDENTITY="${NIB_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ {print $2; exit}')}"
codesign --force --options runtime --timestamp=none --sign "${IDENTITY:--}" "$APP"
echo "Signed with: ${IDENTITY:-ad-hoc}"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
    pkill -x Nib || true
    rm -rf /Applications/Nib.app
    cp -R "$APP" /Applications/Nib.app
    open /Applications/Nib.app
    echo "Installed /Applications/Nib.app"
fi
