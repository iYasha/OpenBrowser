#!/bin/bash
# Actual SidebarStore/model refresh and production bootstrap binding; no Chromium/model inference.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-link-summary-hooks.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -emit-module -emit-object -parse-as-library -module-name OpenBrowserCEF \
  Tests/LinkSummarySupport/OpenBrowserCEF.swift -emit-module-path "$TEST_DIR/OpenBrowserCEF.swiftmodule" -o "$TEST_DIR/OpenBrowserCEF.o"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} -I "$TEST_DIR" "$TEST_DIR/OpenBrowserCEF.o" \
  "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/Perf/Perf.swift \
  Sources/OpenBrowser/Services/Import/*.swift Sources/OpenBrowser/Services/SidebarStore.swift Sources/OpenBrowser/Services/SidebarIntegrity.swift \
  Sources/OpenBrowser/Services/Persistence.swift Sources/OpenBrowser/Services/SettingsSyncService.swift Sources/OpenBrowser/Services/CloudSyncMirror.swift Sources/OpenBrowser/Services/CloudSyncTransport.swift Sources/OpenBrowser/Services/EaselFolder.swift Sources/OpenBrowser/Services/BundleDirectory.swift \
  Tests/Support/LegacyLiveFolderResults.swift Sources/OpenBrowser/Services/FaviconCache.swift Sources/OpenBrowser/Services/SafeStorage.swift Sources/OpenBrowser/App/EngineFramework.swift \
  Sources/OpenBrowser/Services/OpenBrowserLog.swift Sources/OpenBrowser/Services/Scheduler.swift Sources/OpenBrowser/Services/TidyTabsService.swift Sources/OpenBrowser/Services/TidyTabsModel.swift \
  Sources/OpenBrowser/Services/LinkSummaryFetch.swift Sources/OpenBrowser/Services/LinkSummaryImageFetch.swift Sources/OpenBrowser/Services/LinkSummaryService.swift \
  Sources/OpenBrowser/UI/LinkSummaryPreview.swift Sources/OpenBrowser/UI/LinkSummaryShareImage.swift Sources/OpenBrowser/UI/LinkSummaryEligibility.swift Sources/OpenBrowser/UI/ReduceMotion.swift \
  Tests/Support/ManualScheduler.swift Tests/LinkSummaryHooksTests.swift -o "$TEST_DIR/link-summary-hooks-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/link-summary-hooks-tests" "$OPENBROWSER_TEST_KEEP/"
"$TEST_DIR/link-summary-hooks-tests" "$@"
