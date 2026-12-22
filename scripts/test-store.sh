#!/bin/bash
# The production store, AppComposition and importers on a manual clock; no Chromium or AppKit windows.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-store-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/Perf/Perf.swift \
  Sources/OpenBrowser/Services/Import/*.swift \
  Sources/OpenBrowser/Services/SemanticHistoryIndex.swift Sources/OpenBrowser/Services/SemanticHistoryService.swift \
  Sources/OpenBrowser/Services/SidebarStore.swift Sources/OpenBrowser/Services/SidebarIntegrity.swift Sources/OpenBrowser/Services/Persistence.swift \
  Sources/OpenBrowser/Services/SettingsSyncService.swift Sources/OpenBrowser/Services/CloudSyncMirror.swift Sources/OpenBrowser/Services/CloudSyncTransport.swift Sources/OpenBrowser/Services/EaselFolder.swift Sources/OpenBrowser/Services/BundleDirectory.swift \
  Tests/Support/LegacyLiveFolderResults.swift Sources/OpenBrowser/Services/FaviconCache.swift Sources/OpenBrowser/Services/SafeStorage.swift Sources/OpenBrowser/App/EngineFramework.swift \
  Sources/OpenBrowser/Services/OpenBrowserLog.swift Sources/OpenBrowser/Services/Scheduler.swift \
  Sources/OpenBrowser/App/AppComposition.swift Sources/OpenBrowser/App/FeatureFlags.swift \
  Tests/Support/ManualScheduler.swift Tests/StoreTests.swift -o "$TEST_DIR/store-tests"
# The slowest tests (StoreTests.apart) run in processes of their own, at the same time as the rest, which run as
# REST processes of every REST-th test (one process took ~10 s for them, 7 Dec 2026).
REST=4
parts=()
for r in $(seq 1 $REST); do parts+=("--rest $r/$REST"); done
for p in $("$TEST_DIR/store-tests" --parts); do parts+=("--part $p"); done
pids=()
for k in "${!parts[@]}"; do
  # shellcheck disable=SC2086 # "--rest k/n" and "--part <name>" are two words each
  "$TEST_DIR/store-tests" ${parts[$k]} >"$TEST_DIR/part-$k.log" 2>&1 & pids+=($!)
done
failed=0
for k in "${!parts[@]}"; do
  wait "${pids[$k]}" || failed=1
  cat "$TEST_DIR/part-$k.log"
done
[ "$failed" = 0 ]
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/store-tests" "$OPENBROWSER_TEST_KEEP/"
