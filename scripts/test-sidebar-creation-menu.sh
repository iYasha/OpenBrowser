#!/bin/bash
# The sidebar + menu (Arc's ArcMenu from the + button): rows, keys, clicks, the open/close animation
# and the + turning into an ×.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-creation-menu-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/Motion.swift \
  Sources/OpenBrowser/UI/ReduceMotion.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/SidebarCreationMenuLayout.swift Sources/OpenBrowser/UI/Sidebar/SidebarCreationMenu.swift \
  Sources/OpenBrowser/UI/Sidebar/List/ChevronTurnView.swift \
  Tests/SidebarCreationMenuTests.swift \
  -o "$TEST_DIR/creation-menu-tests"
"$TEST_DIR/creation-menu-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/creation-menu-tests" "$OPENBROWSER_TEST_KEEP/"
