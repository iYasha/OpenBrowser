#!/bin/bash
# DarkWebsitesSetting reset deduplication and idle timer lifecycle for LiveFolderManager and SoftwareUpdater.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-idle-timers-prefs.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name OpenBrowserCEF \
  Tests/IdleTimersSupport/OpenBrowserCEF.swift -o "$TEST_DIR/libOpenBrowserCEF.dylib" \
  -Xlinker -install_name -Xlinker @rpath/libOpenBrowserCEF.dylib \
  -emit-module-path "$TEST_DIR/OpenBrowserCEF.swiftmodule"
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name Sparkle \
  Tests/IdleTimersSupport/Sparkle.swift -o "$TEST_DIR/libSparkle.dylib" \
  -Xlinker -install_name -Xlinker @rpath/libSparkle.dylib \
  -emit-module-path "$TEST_DIR/Sparkle.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" -I "$TEST_DIR" -L "$TEST_DIR" -lOpenBrowserCEF -lSparkle \
  Sources/OpenBrowser/Perf/Perf.swift \
  Sources/OpenBrowser/Services/Persistence.swift \
  Sources/OpenBrowser/Services/OpenBrowserLog.swift \
  Sources/OpenBrowser/Services/Scheduler.swift \
  Sources/OpenBrowser/Services/ProfileLoads.swift \
  Sources/OpenBrowser/Services/DarkWebsitesSetting.swift \
  Sources/OpenBrowser/Services/LiveFolderManager.swift \
  Sources/OpenBrowser/Services/SoftwareUpdater.swift \
  Tests/Support/ManualScheduler.swift \
  Tests/IdleTimersPrefsTests.swift -o "$TEST_DIR/idle-timers-prefs-tests"
"$TEST_DIR/idle-timers-prefs-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/idle-timers-prefs-tests" "$OPENBROWSER_TEST_KEEP/"
