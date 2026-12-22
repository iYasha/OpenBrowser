#!/bin/bash
# Lazy space mounting lifecycle and jump/swipe readiness rules; no Chromium or window.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-space-pager.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/SpacePagerWindow.swift Tests/SpacePagerWindowTests.swift \
  -o "$TEST_DIR/space-pager-tests"
"$TEST_DIR/space-pager-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/space-pager-tests" "$OPENBROWSER_TEST_KEEP/"
