#!/bin/bash
# Production sidebar lifecycle and shared hit geometry; no Chromium/profile/input events.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-sidebar-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" \
  Sources/OpenBrowser/UI/Windows/FloatingSidebar.swift Sources/OpenBrowser/UI/Windows/InWindowPanel.swift Sources/OpenBrowser/App/FeatureFlags.swift Sources/OpenBrowser/UI/LayerCorners.swift Sources/OpenBrowser/UI/Windows/FloatingSidebarGround.swift Sources/OpenBrowser/UI/WindowColourProbe.swift Sources/OpenBrowser/UI/Windows/FullScreenTitleBarBacking.swift Sources/OpenBrowser/UI/Windows/WindowLights.swift Sources/OpenBrowser/UI/Windows/ChromiumWindowCorners.swift Sources/OpenBrowser/UI/ReduceTransparency.swift Sources/OpenBrowser/UI/ReduceMotion.swift Sources/OpenBrowser/UI/PointerHover.swift Sources/OpenBrowser/UI/ResizeHandleView.swift \
  Tests/FloatingSidebarTests.swift \
  -o "$TEST_DIR/sidebar-tests"
OPENBROWSER_FLAGS=sidebar=panels "$TEST_DIR/sidebar-tests"
# Again with the sidebar drawn in the browser window instead of its panels (#1927).
OPENBROWSER_FLAGS=sidebar=window "$TEST_DIR/sidebar-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/sidebar-tests" "$OPENBROWSER_TEST_KEEP/"
