#!/bin/sh
if [ -n "${ZSH_VERSION:-}" ]; then emulate sh; fi
set -eu
if (set -o pipefail) 2>/dev/null; then set -o pipefail; fi

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
ROOT_DIR="$(CDPATH='' cd -- "$SCRIPT_DIR/.." && pwd)"
CLT_FRAMEWORKS="/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
DEV_DIR="$(xcode-select -p)"

cd -- "$ROOT_DIR"
set -f
set -- ${SWIFT_BUILD_FLAGS:-}
set +f
if [ "$DEV_DIR" = "/Library/Developer/CommandLineTools" ]; then
    swift test "$@" \
        -Xswiftc "-F${CLT_FRAMEWORKS}" \
        -Xlinker "-F${CLT_FRAMEWORKS}" \
        -Xlinker -rpath -Xlinker "${CLT_FRAMEWORKS}"
else
    swift test "$@"
fi
