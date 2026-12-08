#!/bin/sh
if [ -n "${ZSH_VERSION:-}" ]; then emulate sh; fi
set -eu
if (set -o pipefail) 2>/dev/null; then set -o pipefail; fi

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
ROOT_DIR="$(CDPATH='' cd -- "$SCRIPT_DIR/.." && pwd)"
CONFIG="${1:-release}"
APP_DIR="$ROOT_DIR/build/Racoon.app"

resolve_sign_identity() {
    if [ -n "${CODESIGN_IDENTITY:-}" ]; then
        printf '%s\n' "$CODESIGN_IDENTITY"
        return
    fi

    _identities="$(security find-identity -v -p codesigning 2>/dev/null || true)"
    for _pattern in '"Racoon Dev"' '"Apple Development:' '"Developer ID Application:'; do
        _hash="$(printf '%s\n' "$_identities" | awk -v pat="$_pattern" 'index($0, pat) { print $2; exit }')"
        if [ -n "$_hash" ]; then
            printf '%s\n' "$_hash"
            return
        fi
    done

    printf '%s\n' "-"
}

SIGN_IDENTITY="$(resolve_sign_identity)"

cd -- "$ROOT_DIR"
set -f
set -- ${SWIFT_BUILD_FLAGS:-}
set +f
swift build -c "$CONFIG" "$@"
BIN_DIR="$(swift build -c "$CONFIG" "$@" --show-bin-path)"
BIN_PATH="$BIN_DIR/RacoonApp"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/RacoonApp"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
cp "$ROOT_DIR/Sources/RacoonApp/Resources/MenuBarIcon.png" "$APP_DIR/Contents/Resources/MenuBarIcon.png"
cp "$ROOT_DIR/Sources/RacoonApp/Resources/AppIcon.png" "$APP_DIR/Contents/Resources/AppIcon.png"

codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_DIR"
printf 'Built %s (signed with: %s)\n' "$APP_DIR" "$SIGN_IDENTITY"
if [ "$SIGN_IDENTITY" = "-" ]; then
    printf '%s\n' "Note: Ad-hoc signing pins macOS TCC permissions to each build's cdhash, so rebuilds invalidate grants."
    printf '%s\n' "      Create a 'Racoon Dev' Code Signing certificate in Keychain Access (or set CODESIGN_IDENTITY) to keep grants across builds."
fi
