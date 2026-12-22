#!/bin/bash
# Tidy Tab Titles' model adapter and Arc's answer schema, without Chromium or an app window.
# --real also asks the Mac's own model (needs Apple Intelligence) and prints the names it picks.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-tidy-titles-model.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/TidyTitles.swift Sources/OpenBrowser/Services/TidyTitlesModel.swift \
  Sources/OpenBrowser/UI/Sidebar/List/TidyTitleLayout.swift \
  Tests/TidyTitlesModelTests.swift -o "$TEST_DIR/tidy-titles-model-tests"
"$TEST_DIR/tidy-titles-model-tests" "$@"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/tidy-titles-model-tests" "$OPENBROWSER_TEST_KEEP/"
