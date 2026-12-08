#!/bin/sh
if [ -n "${ZSH_VERSION:-}" ]; then emulate sh; fi
set -eu
if (set -o pipefail) 2>/dev/null; then set -o pipefail; fi

BUNDLE_ID="${1:-com.racoon.app}"
tccutil reset ListenEvent "$BUNDLE_ID" || true
tccutil reset Accessibility "$BUNDLE_ID" || true
printf 'Reset Input Monitoring and Accessibility TCC entries for %s\n' "$BUNDLE_ID"
