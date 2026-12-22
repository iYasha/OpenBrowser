#!/bin/bash
# The production grouping adapter and SDK schema, without Chromium or an app window.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-tidy-tabs-model.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/TidyTabs.swift Sources/OpenBrowser/Services/TidyTabsModel.swift \
  Tests/TidyTabsModelTests.swift -o "$TEST_DIR/tidy-tabs-model-tests"
"$TEST_DIR/tidy-tabs-model-tests" "$@"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/tidy-tabs-model-tests" "$OPENBROWSER_TEST_KEEP/"
