#!/bin/bash
# Builds dist/ControlMo-v<version>.dmg from dist/ControlMo.app.
# Optionally signs and notarizes:
#
#   CODESIGN_IDENTITY="Developer ID Application: …" \
#   NOTARY_PROFILE="controlmo" \
#   bash scripts/build-dmg.sh
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="ControlMo"
VERSION="$(cat VERSION)"
DIST_DIR="dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
DMG_PATH="$DIST_DIR/$APP_NAME-v$VERSION.dmg"
DMG_TEMP="$DIST_DIR/dmg_temp"

bash scripts/build-app.sh

echo "💿 Building DMG"
rm -f "$DMG_PATH"
rm -rf "$DMG_TEMP"
mkdir -p "$DMG_TEMP"
cp -R "$APP_BUNDLE" "$DMG_TEMP/"
ln -s /Applications "$DMG_TEMP/Applications"

hdiutil create -volname "$APP_NAME" \
    -srcfolder "$DMG_TEMP" \
    -ov -format UDZO \
    "$DMG_PATH"
rm -rf "$DMG_TEMP"

if [[ -n "${CODESIGN_IDENTITY:-}" ]]; then
    codesign --force --timestamp --sign "$CODESIGN_IDENTITY" "$DMG_PATH"
fi

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    echo "📮 Notarizing (profile: $NOTARY_PROFILE)"
    xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG_PATH"
    spctl --assess --type open --context context:primary-signature -v "$DMG_PATH"
else
    echo "⚠️  NOTARY_PROFILE not set: skipping notarization."
fi

echo "✅ DMG: $DMG_PATH ($(du -h "$DMG_PATH" | cut -f1))"
