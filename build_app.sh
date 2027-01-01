#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="KinetiDesk"
APP_BUNDLE="$PROJECT_DIR/$APP_NAME.app"
BIN_PATH="$PROJECT_DIR/.build/$APP_NAME"

XCODE_SWIFTC="/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"
XCODE_SDK="/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"

if [ -x "$XCODE_SWIFTC" ] && [ -d "$XCODE_SDK" ]; then
    SWIFTC="$XCODE_SWIFTC"
    SDK_ARGS=(-sdk "$XCODE_SDK")
else
    SWIFTC="swiftc"
    SDK_ARGS=()
fi

mkdir -p "$PROJECT_DIR/.build"

echo "▸ Compiling $APP_NAME with $SWIFTC (release)..."
SOURCES=()
while IFS= read -r -d '' file; do
    SOURCES+=("$file")
done < <(find "$PROJECT_DIR/Sources/DriftWall" -name '*.swift' -print0 | sort -z)

"$SWIFTC" \
    -O \
    -swift-version 5 \
    -parse-as-library \
    -disable-sandbox \
    -target arm64-apple-macosx14.0 \
    "${SDK_ARGS[@]}" \
    -framework AppKit \
    -framework AVFoundation \
    -framework SwiftUI \
    -framework WebKit \
    -framework ImageIO \
    -framework CoreGraphics \
    -framework CoreImage \
    -framework QuartzCore \
    -framework IOKit \
    -framework UniformTypeIdentifiers \
    "${SOURCES[@]}" \
    -o "$BIN_PATH"

echo "▸ Assembling $APP_NAME.app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources/Presets"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$PROJECT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

if [ -f "$PROJECT_DIR/Resources/AppIcon.icns" ]; then
    cp "$PROJECT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi

if [ -d "$PROJECT_DIR/Resources/Presets" ]; then
    cp -R "$PROJECT_DIR/Resources/Presets/"* "$APP_BUNDLE/Contents/Resources/Presets/"
fi

if [ -f "$PROJECT_DIR/community-api/src/index.js" ]; then
    mkdir -p "$APP_BUNDLE/Contents/Resources/CommunityAPI"
    cp "$PROJECT_DIR/community-api/src/index.js" "$APP_BUNDLE/Contents/Resources/CommunityAPI/index.js"
    cp "$PROJECT_DIR/community-api/schema.sql" "$APP_BUNDLE/Contents/Resources/CommunityAPI/schema.sql"
fi

echo "▸ Ad-hoc signing $APP_NAME.app..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "✓ Built successfully: $APP_BUNDLE"
