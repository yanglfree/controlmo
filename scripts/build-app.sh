#!/bin/bash
# Builds dist/ControlMo.app. Signs it when CODESIGN_IDENTITY is set.
#
#   bash scripts/build-app.sh
#   CODESIGN_IDENTITY="Developer ID Application: …" bash scripts/build-app.sh
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="ControlMo"
BUNDLE_ID="com.controlmo.app"
VERSION="$(cat VERSION)"
DIST_DIR="dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
BINARY=".build/release/$APP_NAME"

echo "🔨 Building $APP_NAME v$VERSION"
swift build -c release

if [[ ! -f "$BINARY" ]]; then
    echo "❌ Build failed: $BINARY not found"
    exit 1
fi

echo "📁 Assembling app bundle"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BINARY" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp Resources/Info.plist "$APP_BUNDLE/Contents/Info.plist"

# Keep the bundle the single source of truth for version and identifier.
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP_BUNDLE/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $VERSION" "$APP_BUNDLE/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $BUNDLE_ID" "$APP_BUNDLE/Contents/Info.plist"

if [[ -f Resources/AppIcon.png ]]; then
    echo "🎨 Generating app icon"
    ICONSET="$DIST_DIR/AppIcon.iconset"
    rm -rf "$ICONSET"
    mkdir -p "$ICONSET"
    for size in 16 32 128 256 512; do
        sips -z "$size" "$size" Resources/AppIcon.png \
            --out "$ICONSET/icon_${size}x${size}.png" > /dev/null
        double=$((size * 2))
        sips -z "$double" "$double" Resources/AppIcon.png \
            --out "$ICONSET/icon_${size}x${size}@2x.png" > /dev/null
    done
    iconutil -c icns "$ICONSET" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
    rm -rf "$ICONSET"
fi

if [[ -n "${CODESIGN_IDENTITY:-}" ]]; then
    echo "🔏 Signing with: $CODESIGN_IDENTITY"
    codesign --force --options runtime --timestamp \
        --sign "$CODESIGN_IDENTITY" "$APP_BUNDLE"
    codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
else
    echo "⚠️  CODESIGN_IDENTITY not set: the bundle stays linker-signed."
    echo "    Gatekeeper will reject it on other Macs; see README for signing."
fi

echo "✅ App: $APP_BUNDLE"
