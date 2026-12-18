#!/bin/bash
# When the first Safe Browsing list update after a launch goes out (Sources/OpenBrowserCEF/OpenBrowserSafeBrowsingUpdate.h, built into
# Chrome's framework by engine/chromium/patches/safe-browsing-launch-update.patch), called from Swift (#1444).
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-safe-browsing-update.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  -import-objc-header Sources/OpenBrowserCEF/OpenBrowserSafeBrowsingUpdate.h \
  Tests/SafeBrowsingUpdateTests.swift -o "$TEST_DIR/safe-browsing-update-tests"
"$TEST_DIR/safe-browsing-update-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/safe-browsing-update-tests" "$OPENBROWSER_TEST_KEEP/"
