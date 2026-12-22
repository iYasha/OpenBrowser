#!/bin/bash
# Native pinned-title font and current drawable-width contract, without Chromium or visible windows.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-tidy-title-layout.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/TidyTitles.swift Sources/OpenBrowser/UI/Sidebar/List/TidyTitleLayout.swift \
  Sources/OpenBrowser/UI/Sidebar/List/TidyTitleSweep.swift \
  Tests/TidyTitleLayoutTests.swift -o "$TEST_DIR/tidy-title-layout-tests"
"$TEST_DIR/tidy-title-layout-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/tidy-title-layout-tests" "$OPENBROWSER_TEST_KEEP/"
