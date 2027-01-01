#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_DIR"

XCODE_SWIFTC="/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"
XCODE_SDK="/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"

mkdir -p "$PROJECT_DIR/.build"
TEST_BIN="$PROJECT_DIR/.build/DriftWallTests"

SOURCES=()
while IFS= read -r -d '' file; do
    if [[ "$(basename "$file")" != "DriftWallApp.swift" ]]; then
        SOURCES+=("$file")
    fi
done < <(find "$PROJECT_DIR/Sources/DriftWall" -name '*.swift' -print0 | sort -z)

echo "▸ Compiling KinetiDesk test runner..."
"$XCODE_SWIFTC" \
    -swift-version 5 \
    -parse-as-library \
    -disable-sandbox \
    -target arm64-apple-macosx14.0 \
    -sdk "$XCODE_SDK" \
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
    "$PROJECT_DIR/tests/DriftWallTests.swift" \
    -o "$TEST_BIN"

if [[ "${1:-}" == "--build-only" ]]; then
    echo "✓ Test runner compiled: $TEST_BIN"
    exit 0
fi

echo "▸ Running automated tests..."
"$TEST_BIN" "$PROJECT_DIR"
