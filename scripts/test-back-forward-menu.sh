#!/bin/bash
# Right-click or hold Back or Forward (#416): the history menu's view and window off screen, and
# the button's hold. OPENBROWSER_BACK_FORWARD_MENU_SNAPSHOT=<png> also draws the menu there.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-back-forward-menu-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/BackForwardMenu.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/Motion.swift \
  Sources/OpenBrowser/UI/ReduceMotion.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/SidebarCreationMenuLayout.swift Sources/OpenBrowser/UI/Sidebar/SidebarCreationMenu.swift \
  Sources/OpenBrowser/UI/BackForwardMenuView.swift \
  Sources/OpenBrowser/UI/ButtonHold.swift \
  Tests/BackForwardMenuViewTests.swift \
  -o "$TEST_DIR/back-forward-menu-tests"
"$TEST_DIR/back-forward-menu-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/back-forward-menu-tests" "$OPENBROWSER_TEST_KEEP/"
