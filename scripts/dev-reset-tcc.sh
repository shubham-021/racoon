#!/usr/bin/env bash
set -euo pipefail

BUNDLE_ID="${1:-com.racoon.app}"
tccutil reset ListenEvent "$BUNDLE_ID" || true
tccutil reset Accessibility "$BUNDLE_ID" || true
echo "Reset Input Monitoring and Accessibility TCC entries for $BUNDLE_ID"
