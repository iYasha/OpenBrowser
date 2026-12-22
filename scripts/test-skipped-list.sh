#!/bin/bash
# The import window's skipped list (SkippedList) off screen: a long list opens without building every row.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-skipped-list.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/ImportReport.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/L10n*.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/ImportedAddress.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/AppLinks.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPBlocker.swift \
  Sources/OpenBrowser/UI/Onboarding/ImportColors.swift Sources/OpenBrowser/UI/Onboarding/SkippedList.swift \
  Tests/SkippedListTests.swift -o "$TEST_DIR/skipped-list-tests"
"$TEST_DIR/skipped-list-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/skipped-list-tests" "$OPENBROWSER_TEST_KEEP/"
