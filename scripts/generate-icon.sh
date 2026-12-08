#!/bin/sh
if [ -n "${ZSH_VERSION:-}" ]; then emulate sh; fi
set -eu
if (set -o pipefail) 2>/dev/null; then set -o pipefail; fi

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
ROOT_DIR="$(CDPATH='' cd -- "$SCRIPT_DIR/.." && pwd)"
SRC_PNG="${1:-$ROOT_DIR/racoon.png}"
ICONSET_DIR="$(mktemp -d /tmp/RacoonIcon.XXXXXX)/Racoon.iconset"

mkdir -p "$ICONSET_DIR" "$ROOT_DIR/Resources" "$ROOT_DIR/Sources/RacoonApp/Resources"
trap 'rm -rf "$(dirname -- "$ICONSET_DIR")"' EXIT

sips -z 16 16     "$SRC_PNG" --out "$ICONSET_DIR/icon_16x16.png" >/dev/null
sips -z 32 32     "$SRC_PNG" --out "$ICONSET_DIR/icon_16x16@2x.png" >/dev/null
sips -z 32 32     "$SRC_PNG" --out "$ICONSET_DIR/icon_32x32.png" >/dev/null
sips -z 64 64     "$SRC_PNG" --out "$ICONSET_DIR/icon_32x32@2x.png" >/dev/null
sips -z 128 128   "$SRC_PNG" --out "$ICONSET_DIR/icon_128x128.png" >/dev/null
sips -z 256 256   "$SRC_PNG" --out "$ICONSET_DIR/icon_128x128@2x.png" >/dev/null
sips -z 256 256   "$SRC_PNG" --out "$ICONSET_DIR/icon_256x256.png" >/dev/null
sips -z 512 512   "$SRC_PNG" --out "$ICONSET_DIR/icon_256x256@2x.png" >/dev/null
sips -z 512 512   "$SRC_PNG" --out "$ICONSET_DIR/icon_512x512.png" >/dev/null
sips -z 1024 1024 "$SRC_PNG" --out "$ICONSET_DIR/icon_512x512@2x.png" >/dev/null

iconutil -c icns "$ICONSET_DIR" -o "$ROOT_DIR/Resources/AppIcon.icns"

cp "$SRC_PNG" "$ROOT_DIR/Sources/RacoonApp/Resources/AppIcon.png"
sips -z 512 512 "$ROOT_DIR/Sources/RacoonApp/Resources/AppIcon.png" >/dev/null

sips -c 1010 1010 "$SRC_PNG" --out "$ROOT_DIR/Sources/RacoonApp/Resources/MenuBarIcon.png" >/dev/null
sips -z 36 36 "$ROOT_DIR/Sources/RacoonApp/Resources/MenuBarIcon.png" >/dev/null

printf 'Generated AppIcon.icns and app image resources from %s\n' "$SRC_PNG"
