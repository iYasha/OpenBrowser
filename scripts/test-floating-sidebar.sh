#!/bin/bash
# Production sidebar lifecycle and shared hit geometry; no CEF/profile/input events.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-sidebar-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" \
  Sources/OpenBrowser/UI/Windows/FloatingSidebar.swift Sources/OpenBrowser/UI/Windows/FloatingSidebarGround.swift Sources/OpenBrowser/UI/WindowColourProbe.swift Sources/OpenBrowser/UI/Windows/FullScreenTitleBarBacking.swift Sources/OpenBrowser/UI/Windows/WindowLights.swift Sources/OpenBrowser/UI/Windows/ChromiumWindowCorners.swift Sources/OpenBrowser/UI/ReduceTransparency.swift Sources/OpenBrowser/UI/ReduceMotion.swift Sources/OpenBrowser/UI/PointerHover.swift Sources/OpenBrowser/UI/ResizeHandleView.swift \
  Tests/FloatingSidebarTests.swift \
  -o "$TEST_DIR/sidebar-tests"
"$TEST_DIR/sidebar-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/sidebar-tests" "$OPENBROWSER_TEST_KEEP/"
