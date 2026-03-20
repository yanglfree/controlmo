#!/bin/bash
# ControlMo - Build and Package Script
# Creates .app bundle and optionally .dmg for distribution

set -e

APP_NAME="ControlMo"
BUNDLE_ID="com.controlmo.app"
VERSION="1.0.0"
BUILD_DIR=".build"
DIST_DIR="dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"

echo "🔨 Building $APP_NAME v$VERSION..."
echo "=================================="

# Step 1: Build release binary
echo ""
echo "📦 Step 1/4: Compiling release build..."
swift build -c release 2>&1
BINARY="$BUILD_DIR/release/$APP_NAME"

if [ ! -f "$BINARY" ]; then
    echo "❌ Build failed: binary not found at $BINARY"
    exit 1
fi
echo "✅ Binary built: $(du -h "$BINARY" | cut -f1)"

# Step 2: Create .app bundle
echo ""
echo "📁 Step 2/4: Creating app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

# Copy binary
cp "$BINARY" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

# Create Info.plist
cat > "$APP_BUNDLE/Contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
</dict>
</plist>
PLIST

# Convert and copy icon
echo ""
echo "🎨 Step 3/4: Processing app icon..."
ICON_SRC="Resources/AppIcon.png"
if [ -f "$ICON_SRC" ]; then
    ICONSET_DIR="$DIST_DIR/AppIcon.iconset"
    mkdir -p "$ICONSET_DIR"

    # Generate required icon sizes (skip sizes larger than source)
    for size in 16 32 64 128 256 512; do
        sips -z $size $size "$ICON_SRC" --out "$ICONSET_DIR/icon_${size}x${size}.png" > /dev/null 2>&1
    done

    # Create @2x variants by copying the double-size versions
    cp "$ICONSET_DIR/icon_32x32.png"   "$ICONSET_DIR/icon_16x16@2x.png"   2>/dev/null || true
    cp "$ICONSET_DIR/icon_64x64.png"   "$ICONSET_DIR/icon_32x32@2x.png"   2>/dev/null || true
    cp "$ICONSET_DIR/icon_256x256.png" "$ICONSET_DIR/icon_128x128@2x.png" 2>/dev/null || true
    cp "$ICONSET_DIR/icon_512x512.png" "$ICONSET_DIR/icon_256x256@2x.png" 2>/dev/null || true

    # For 512@2x, resize source to 1024 if possible
    sips -z 1024 1024 "$ICON_SRC" --out "$ICONSET_DIR/icon_512x512@2x.png" > /dev/null 2>&1

    # Remove the 64x64 (not a standard iconset size)
    rm -f "$ICONSET_DIR/icon_64x64.png"

    # Convert to .icns
    iconutil -c icns "$ICONSET_DIR" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns" 2>&1 || {
        echo "⚠️  iconutil failed, copying PNG as fallback"
        cp "$ICON_SRC" "$APP_BUNDLE/Contents/Resources/AppIcon.png"
    }
    rm -rf "$ICONSET_DIR"
    echo "✅ App icon created"
else
    echo "⚠️  No icon found at $ICON_SRC, skipping icon"
fi

# Step 4: Create DMG
echo ""
echo "💿 Step 4/4: Creating DMG..."
DMG_NAME="$APP_NAME-v$VERSION.dmg"
DMG_PATH="$DIST_DIR/$DMG_NAME"
DMG_TEMP="$DIST_DIR/dmg_temp"

rm -f "$DMG_PATH"
rm -rf "$DMG_TEMP"
mkdir -p "$DMG_TEMP"

# Copy .app to temp dir
cp -R "$APP_BUNDLE" "$DMG_TEMP/"

# Create symlink to /Applications
ln -s /Applications "$DMG_TEMP/Applications"

# Create DMG
hdiutil create -volname "$APP_NAME" \
    -srcfolder "$DMG_TEMP" \
    -ov -format UDZO \
    "$DMG_PATH" > /dev/null 2>&1

rm -rf "$DMG_TEMP"

echo "✅ DMG created: $DMG_PATH ($(du -h "$DMG_PATH" | cut -f1))"

# Summary
echo ""
echo "=================================="
echo "✅ Build complete!"
echo ""
echo "  App:  $APP_BUNDLE"
echo "  DMG:  $DMG_PATH"
echo ""
echo "To install:"
echo "  1. Open $DMG_NAME"
echo "  2. Drag ControlMo to Applications"
echo "  3. Launch from Applications"
echo "=================================="
