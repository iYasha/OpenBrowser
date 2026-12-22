#!/bin/bash
# Arc's short-handled magnifier (ArcGlassImage): real AppKit drawing into a bitmap, without Chromium or windows.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-arc-glass.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/SidebarAddressField.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/L10n*.swift Sources/OpenBrowser/UI/Sidebar/ArcGlassImage.swift \
  Tests/ArcGlassImageTests.swift -o "$TEST_DIR/arc-glass-tests"
"$TEST_DIR/arc-glass-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/arc-glass-tests" "$OPENBROWSER_TEST_KEEP/"
