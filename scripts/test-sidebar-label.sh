#!/bin/bash
# A sidebar name on whole pixels on a 1x screen where macOS smears it (#2374): SidebarLabel in a real window, no Chromium.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-sidebar-label.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" \
  Sources/OpenBrowser/UI/Sidebar/List/SidebarLabel.swift Tests/SidebarLabelTests.swift \
  -o "$TEST_DIR/sidebar-label-tests"
"$TEST_DIR/sidebar-label-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/sidebar-label-tests" "$OPENBROWSER_TEST_KEEP/"
