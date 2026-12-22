#!/bin/bash
# Decisions pulled out of the window controllers (extension clicks, DevTools toggle, feature flags).
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-policy-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
extra_flags=${OPENBROWSER_TEST_SWIFTC_FLAGS:-}
read -r -a swift_flags <<< "-swift-version 5 -parse-as-library ${extra_flags//$'\n'/ }"
xcrun swiftc "${swift_flags[@]}" "${OPENBROWSERCORE[@]}" \
  Sources/OpenBrowser/UI/Windows/ExtensionLaunch.swift Sources/OpenBrowser/Services/DevToolsToggle.swift Sources/OpenBrowser/App/FeatureFlags.swift \
  Sources/OpenBrowser/App/AppDelegate+Handoff.swift Sources/OpenBrowser/Services/Scheduler.swift \
  Sources/OpenBrowser/Services/MediaFolderScan.swift Sources/OpenBrowser/Services/FolderWatch.swift Sources/OpenBrowser/Services/FileCopy.swift Sources/OpenBrowser/UI/Windows/SidebarWheel.swift \
  Sources/OpenBrowser/UI/Windows/PageContextMenuFocus.swift \
  Tests/Support/ManualScheduler.swift Tests/PolicyTests.swift -o "$TEST_DIR/policy-tests"
"$TEST_DIR/policy-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/policy-tests" "$OPENBROWSER_TEST_KEEP/"
