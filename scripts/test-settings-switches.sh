#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-settings-switches.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/UI/Settings/SettingsKit.swift \
  Tests/SettingsSwitchesTests.swift -o "$TEST_DIR/settings-switches-tests"
"$TEST_DIR/settings-switches-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/settings-switches-tests" "$OPENBROWSER_TEST_KEEP/"
