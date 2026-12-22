#!/bin/bash
# Compile production LiveCalendarClient.swift + HiddenPage against the deterministic OpenBrowserCEF double.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-live-calendar-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name OpenBrowserCEF \
  Tests/BrowserManagerSupport/OpenBrowserCEF.swift -o "$TEST_DIR/libOpenBrowserCEF.dylib" -Xlinker -install_name -Xlinker @rpath/libOpenBrowserCEF.dylib \
  -emit-module-path "$TEST_DIR/OpenBrowserCEF.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} -I "$TEST_DIR" -L "$TEST_DIR" -lOpenBrowserCEF \
  -Xlinker -rpath -Xlinker @executable_path \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/DateComparison.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/CalendarPreview.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/L10n*.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/DataFolderPath.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/Perf/*.swift \
  Sources/OpenBrowser/Perf/Perf.swift \
  Sources/OpenBrowser/Services/Persistence.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/TabContainer.swift \
  Sources/OpenBrowser/Services/OpenBrowserLog.swift \
  Sources/OpenBrowser/Services/LiveCalendarClient.swift \
  Tests/LiveCalendarLifecycleTests.swift -o "$TEST_DIR/live-calendar-tests"
OPENBROWSER_DATA_DIR="$TEST_DIR/data" "$TEST_DIR/live-calendar-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/live-calendar-tests" "$OPENBROWSER_TEST_KEEP/"
