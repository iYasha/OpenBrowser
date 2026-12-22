#!/bin/bash
# Production download service and store with suspended inference; no Chromium or windows.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-tidy-downloads-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library -emit-module -emit-object -module-name OpenBrowserCEF \
  Tests/Support/TidyDownloadsEngine.swift -emit-module-path "$TEST_DIR/OpenBrowserCEF.swiftmodule" -o "$TEST_DIR/OpenBrowserCEF.o"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} -I "$TEST_DIR" "$TEST_DIR/OpenBrowserCEF.o" \
  "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/Perf/Perf.swift \
  Sources/OpenBrowser/Services/Import/*.swift \
  Sources/OpenBrowser/Services/SidebarStore.swift Sources/OpenBrowser/Services/SidebarIntegrity.swift Sources/OpenBrowser/Services/Persistence.swift \
  Sources/OpenBrowser/Services/SettingsSyncService.swift Sources/OpenBrowser/Services/CloudSyncMirror.swift Sources/OpenBrowser/Services/CloudSyncTransport.swift Sources/OpenBrowser/Services/EaselFolder.swift Sources/OpenBrowser/Services/BundleDirectory.swift \
  Sources/OpenBrowser/Services/FaviconCache.swift Sources/OpenBrowser/Services/SafeStorage.swift Sources/OpenBrowser/App/EngineFramework.swift \
  Sources/OpenBrowser/Services/OpenBrowserLog.swift Sources/OpenBrowser/Services/Scheduler.swift \
  Sources/OpenBrowser/Services/TidyDownloadsService.swift Sources/OpenBrowser/Services/TidyDownloadFiles.swift Sources/OpenBrowser/Services/TidyTabsService.swift Sources/OpenBrowser/Services/TidyTabsModel.swift \
  Sources/OpenBrowser/Services/DownloadHistory.swift Sources/OpenBrowser/Services/DownloadDestinations.swift \
  Tests/Support/TidyDownloadsHistory.swift Tests/Support/ManualScheduler.swift Tests/TidyDownloadsServiceTests.swift -o "$TEST_DIR/tidy-downloads-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/tidy-downloads-tests" "$OPENBROWSER_TEST_KEEP/"
"$TEST_DIR/tidy-downloads-tests" "$@"
