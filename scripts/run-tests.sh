#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EXTRA_FLAGS=(${SWIFT_BUILD_FLAGS:-})
CLT_FRAMEWORKS="/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
DEV_DIR="$(xcode-select -p)"

cd "$ROOT_DIR"
if [[ "$DEV_DIR" == "/Library/Developer/CommandLineTools" ]]; then
    swift test "${EXTRA_FLAGS[@]}" \
        -Xswiftc "-F${CLT_FRAMEWORKS}" \
        -Xlinker "-F${CLT_FRAMEWORKS}" \
        -Xlinker -rpath -Xlinker "${CLT_FRAMEWORKS}"
else
    swift test "${EXTRA_FLAGS[@]}"
fi
