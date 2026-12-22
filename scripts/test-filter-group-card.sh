#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-filter-group.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/UI/Settings/SettingsKit.swift Sources/OpenBrowser/UI/Settings/FilterListGroupCard.swift \
  Tests/FilterListGroupCardTests.swift -o "$TEST_DIR/filter-group-tests"
"$TEST_DIR/filter-group-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/filter-group-tests" "$OPENBROWSER_TEST_KEEP/"
