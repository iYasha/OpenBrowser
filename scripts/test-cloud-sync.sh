#!/bin/bash
# Settings ▸ Sync through CloudKit (#1670): CloudSyncMirror moving whole bundles between two Macs' mirror folders through
# the in-memory transport (no CloudKit, no entitlement). CloudKitSyncTransport is compiled with it, so the real
# transport keeps building without the CloudKit entitlement; nothing here creates one.
set -euo pipefail
cd "$(dirname "$0")/.."

TEST_DIR="$(mktemp -d /tmp/openbrowser-cloud-sync-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT

source scripts/harness-openbrowsercore.sh
extra_flags=${OPENBROWSER_TEST_SWIFTC_FLAGS:-}
read -r -a swift_flags <<< "-swift-version 5 -parse-as-library ${extra_flags//$'\n'/ }"
xcrun swiftc "${swift_flags[@]}" "${OPENBROWSERCORE[@]}" \
  Sources/OpenBrowser/Services/CloudSyncTransport.swift \
  Sources/OpenBrowser/Services/CloudSyncMirror.swift \
  Sources/OpenBrowser/Services/CloudKitSyncTransport.swift \
  Tests/CloudSyncMirrorTests.swift \
  -o "$TEST_DIR/cloud-sync-tests"

# The wiring: SettingsSyncService keeping "Sync with iCloud" in the mirror, on a manual clock, rounds through the same
# in-memory zone (Tests/CloudSyncServiceTests.swift).
xcrun swiftc "${swift_flags[@]}" "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/Perf/Perf.swift \
  Sources/OpenBrowser/Services/Import/*.swift \
  Sources/OpenBrowser/Services/SidebarStore.swift Sources/OpenBrowser/Services/SidebarIntegrity.swift Sources/OpenBrowser/Services/Persistence.swift \
  Sources/OpenBrowser/Services/SettingsSyncService.swift Sources/OpenBrowser/Services/CloudSyncMirror.swift Sources/OpenBrowser/Services/CloudSyncTransport.swift \
  Sources/OpenBrowser/Services/EaselFolder.swift Sources/OpenBrowser/Services/BundleDirectory.swift \
  Sources/OpenBrowser/Services/FaviconCache.swift Sources/OpenBrowser/Services/SafeStorage.swift Sources/OpenBrowser/App/EngineFramework.swift \
  Sources/OpenBrowser/Services/OpenBrowserLog.swift Sources/OpenBrowser/Services/Scheduler.swift \
  Sources/OpenBrowser/App/AppComposition.swift Sources/OpenBrowser/App/FeatureFlags.swift \
  Tests/Support/ManualScheduler.swift Tests/CloudSyncServiceTests.swift -o "$TEST_DIR/cloud-sync-service-tests"
"$TEST_DIR/cloud-sync-service-tests"
"$TEST_DIR/cloud-sync-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/cloud-sync-tests" "$TEST_DIR/cloud-sync-service-tests" "$OPENBROWSER_TEST_KEEP/"
