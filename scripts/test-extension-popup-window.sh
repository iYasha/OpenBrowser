#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-popup-window.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name OpenBrowserCEF \
  Tests/BrowserManagerSupport/OpenBrowserCEF.swift -o "$TEST_DIR/libOpenBrowserCEF.dylib" -Xlinker -install_name -Xlinker @rpath/libOpenBrowserCEF.dylib \
  -emit-module-path "$TEST_DIR/OpenBrowserCEF.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} -I "$TEST_DIR" -L "$TEST_DIR" -lOpenBrowserCEF \
  -Xlinker -rpath -Xlinker @executable_path \
  Sources/OpenBrowser/UI/Windows/ExtensionPopupWindow.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/ExtensionPopupFrame.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/ExtensionPopupFocus.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/ExtensionPopover.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/ExtensionPopupCorner.swift Tests/ExtensionPopupWindowTests.swift \
  -o "$TEST_DIR/popup-window-tests"
env -u OPENBROWSER_DATA_DIR OPENBROWSER_POPUP_TEST_DATA_DIR="$TEST_DIR" "$TEST_DIR/popup-window-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/popup-window-tests" "$OPENBROWSER_TEST_KEEP/"
