#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${1:-release}"
APP_DIR="$ROOT_DIR/build/Racoon.app"
SIGN_IDENTITY="${CODESIGN_IDENTITY:--}"
EXTRA_FLAGS=(${SWIFT_BUILD_FLAGS:-})

cd "$ROOT_DIR"
swift build -c "$CONFIG" "${EXTRA_FLAGS[@]}"
BIN_PATH="$(swift build -c "$CONFIG" "${EXTRA_FLAGS[@]}" --show-bin-path)/RacoonApp"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/RacoonApp"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"

codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_DIR"
echo "Built $APP_DIR"
