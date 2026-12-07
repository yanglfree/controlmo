#!/bin/bash
# Builds dist/ControlMo-v<version>.dmg from dist/ControlMo.app.
#
# Signing is enabled by CODESIGN_IDENTITY. Notarization accepts two credential
# sources, in this order:
#
#   1. NOTARY_PROFILE              keychain profile created with
#                                  `xcrun notarytool store-credentials`
#   2. NOTARY_KEY + NOTARY_KEY_ID + NOTARY_ISSUER
#                                  App Store Connect API key (.p8 file)
#
# Examples:
#   CODESIGN_IDENTITY="Developer ID Application: …" \
#   NOTARY_PROFILE="controlmo" \
#       bash scripts/build-dmg.sh
#
#   CODESIGN_IDENTITY="Developer ID Application: …" \
#   NOTARY_KEY=/tmp/AuthKey.p8 NOTARY_KEY_ID=ABC123 NOTARY_ISSUER=0000-… \
#       bash scripts/build-dmg.sh
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="ControlMo"
VERSION="$(cat VERSION)"
DIST_DIR="dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
DMG_PATH="$DIST_DIR/$APP_NAME-v$VERSION.dmg"
DMG_TEMP="$DIST_DIR/dmg_temp"

NOTARY_ARGS=()
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    NOTARY_ARGS=(--keychain-profile "$NOTARY_PROFILE")
elif [[ -n "${NOTARY_KEY:-}${NOTARY_KEY_ID:-}${NOTARY_ISSUER:-}" ]]; then
    if [[ -z "${NOTARY_KEY:-}" || -z "${NOTARY_KEY_ID:-}" || -z "${NOTARY_ISSUER:-}" ]]; then
        echo "❌ Incomplete API key credentials: set NOTARY_KEY, NOTARY_KEY_ID and NOTARY_ISSUER together."
        exit 1
    fi
    NOTARY_ARGS=(--key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER")
fi

if [[ ${#NOTARY_ARGS[@]} -gt 0 && -z "${CODESIGN_IDENTITY:-}" ]]; then
    echo "❌ Notarization requires a signed app: set CODESIGN_IDENTITY as well."
    exit 1
fi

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
    echo "🔏 Signing DMG"
    codesign --force --timestamp --sign "$CODESIGN_IDENTITY" "$DMG_PATH"
fi

if [[ ${#NOTARY_ARGS[@]} -gt 0 ]]; then
    echo "📮 Notarizing"
    xcrun notarytool submit "$DMG_PATH" "${NOTARY_ARGS[@]}" --wait
    xcrun stapler staple "$DMG_PATH"
    echo "🔎 Gatekeeper assessment"
    spctl --assess --type open --context context:primary-signature -v "$DMG_PATH"
else
    echo "⚠️  No notarization credentials: skipping notarization."
    echo "    Local: NOTARY_PROFILE=<keychain-profile>"
    echo "    CI:    NOTARY_KEY + NOTARY_KEY_ID + NOTARY_ISSUER"
fi

echo "✅ DMG: $DMG_PATH ($(du -h "$DMG_PATH" | cut -f1))"
