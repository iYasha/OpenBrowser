#!/bin/bash
# WebKitStores in a fresh process, as at launch, before anything has touched WebKit.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-webkit-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/Perf/Perf.swift \
  Sources/OpenBrowser/Services/WebKit/WebKitStores.swift Sources/OpenBrowser/Services/Persistence.swift Sources/OpenBrowser/Services/OpenBrowserLog.swift \
  Tests/WebKitStoresTests.swift -o "$TEST_DIR/webkit-tests"
"$TEST_DIR/webkit-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/webkit-tests" "$OPENBROWSER_TEST_KEEP/"
