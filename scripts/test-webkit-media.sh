#!/bin/bash
# What OpenBrowser hands WebKit when it closes a page's media presentations (Tests/WebKitMediaPresentationsTests.swift).
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-webkit-media-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Sources/OpenBrowser/Services/WebKit/WebKitMediaPresentations.swift \
  Tests/WebKitMediaPresentationsTests.swift -o "$TEST_DIR/webkit-media-tests"
"$TEST_DIR/webkit-media-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/webkit-media-tests" "$OPENBROWSER_TEST_KEEP/"
