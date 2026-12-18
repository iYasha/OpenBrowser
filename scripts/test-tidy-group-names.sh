#!/bin/bash
# Max ▸ Tidy Group Names: the production service and store, with a manual clock and a controlled model.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-tidy-group-names.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
# Compile the production drop value without its unrelated AppKit preview/autoscroller (as test-tidy-titles.sh).
{ echo "import Foundation"; sed -n '/^struct SidebarListDrop:/,/^}/p' Sources/OpenBrowser/UI/Sidebar/SidebarListDrop.swift; } > "$TEST_DIR/SidebarListDrop.swift"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/Perf/Perf.swift \
  Sources/OpenBrowser/Services/Import/*.swift \
  Sources/OpenBrowser/Services/SidebarStore.swift Sources/OpenBrowser/Services/SidebarIntegrity.swift Sources/OpenBrowser/Services/Persistence.swift \
  Tests/Support/LegacyLiveFolderResults.swift Sources/OpenBrowser/Services/FaviconCache.swift Sources/OpenBrowser/Services/SafeStorage.swift Sources/OpenBrowser/App/EngineFramework.swift \
  Sources/OpenBrowser/Services/OpenBrowserLog.swift Sources/OpenBrowser/Services/Scheduler.swift \
  Sources/OpenBrowser/Services/TidyGroupNamesService.swift \
  Sources/OpenBrowser/Services/TidyTitlesService.swift Sources/OpenBrowser/Services/TidyTitlesModel.swift Sources/OpenBrowser/Services/TidyTabsService.swift Sources/OpenBrowser/Services/TidyTabsModel.swift \
  Sources/OpenBrowser/UI/Sidebar/List/TidyTitleLayout.swift \
  "$TEST_DIR/SidebarListDrop.swift" Sources/OpenBrowser/UI/Sidebar/List/SpaceListView+Drop.swift \
  Tests/Support/TidyTitlesServiceSupport.swift Tests/Support/ManualScheduler.swift \
  Tests/TidyGroupNamesServiceTests.swift -o "$TEST_DIR/tidy-group-names-tests"
"$TEST_DIR/tidy-group-names-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/tidy-group-names-tests" "$OPENBROWSER_TEST_KEEP/"
