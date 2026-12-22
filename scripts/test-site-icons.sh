#!/bin/bash
# SiteIconLoader and the favicon cache against a site on 127.0.0.1; no Chromium or AppKit windows.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-site-icon-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" \
  Sources/OpenBrowser/Services/SiteIconLoader.swift Sources/OpenBrowser/Services/FaviconCache.swift \
  Sources/OpenBrowser/Services/Persistence.swift Sources/OpenBrowser/Services/OpenBrowserLog.swift Sources/OpenBrowser/Perf/Perf.swift \
  Tests/SiteIconLoaderTests.swift -o "$TEST_DIR/site-icon-tests"
# Each test in a data folder of its own: they all fetch from 127.0.0.1, and the cache keeps icons on disk.
for t in $("$TEST_DIR/site-icon-tests" --list); do OPENBROWSER_DATA_DIR="$TEST_DIR/$t" "$TEST_DIR/site-icon-tests" "$t"; done
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/site-icon-tests" "$OPENBROWSER_TEST_KEEP/"
