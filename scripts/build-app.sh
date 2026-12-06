#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${1:-release}"
APP_DIR="$ROOT_DIR/build/Racoon.app"
EXTRA_FLAGS=(${SWIFT_BUILD_FLAGS:-})

resolve_sign_identity() {
    if [[ -n "${CODESIGN_IDENTITY:-}" ]]; then
        echo "$CODESIGN_IDENTITY"
        return
    fi

    local identities
    identities="$(security find-identity -v -p codesigning 2>/dev/null || true)"
    for pattern in '"Racoon Dev"' '"Apple Development:' '"Developer ID Application:'; do
        local hash
        hash="$(printf '%s\n' "$identities" | awk -v pat="$pattern" 'index($0, pat) { print $2; exit }')"
        if [[ -n "$hash" ]]; then
            echo "$hash"
            return
        fi
    done

    echo "-"
}

SIGN_IDENTITY="$(resolve_sign_identity)"

cd "$ROOT_DIR"
swift build -c "$CONFIG" "${EXTRA_FLAGS[@]}"
BIN_DIR="$(swift build -c "$CONFIG" "${EXTRA_FLAGS[@]}" --show-bin-path)"
BIN_PATH="$BIN_DIR/RacoonApp"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/RacoonApp"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
cp "$ROOT_DIR/Sources/RacoonApp/Resources/MenuBarIcon.png" "$APP_DIR/Contents/Resources/MenuBarIcon.png"
cp "$ROOT_DIR/Sources/RacoonApp/Resources/AppIcon.png" "$APP_DIR/Contents/Resources/AppIcon.png"

codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_DIR"
echo "Built $APP_DIR (signed with: $SIGN_IDENTITY)"
if [[ "$SIGN_IDENTITY" == "-" ]]; then
    echo "Note: Ad-hoc signing pins macOS TCC permissions to each build's cdhash, so rebuilds invalidate grants."
    echo "      Create a 'Racoon Dev' Code Signing certificate in Keychain Access (or set CODESIGN_IDENTITY) to keep grants across builds."
fi
