#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-filter-group.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/SidebarSide.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/FloatingSidebarGeometry.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/PageMargin.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/CornerRoundness.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/DesignScale.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/SettingsRowLayout.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/SettingsRowFit.swift Sources/OpenBrowser/UI/Settings/SettingsKit.swift Sources/OpenBrowser/UI/Settings/FilterListGroupCard.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/SettingsColumns.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/SettingsTab.swift \
  Tests/FilterListGroupCardTests.swift -o "$TEST_DIR/filter-group-tests"
"$TEST_DIR/filter-group-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/filter-group-tests" "$OPENBROWSER_TEST_KEEP/"
