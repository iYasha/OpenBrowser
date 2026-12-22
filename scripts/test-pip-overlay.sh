#!/bin/bash
# Picture in Picture overlay under trackpad events: the real overlay window and view over a stand-in for Chromium's window (transparent, click-through), events routed by AppKit, no Chromium (#534, #573).
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-pip-overlay.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name OpenBrowserCEF \
  Tests/PictureInPictureSupport/OpenBrowserCEF.swift -o "$TEST_DIR/libOpenBrowserCEF.dylib" -Xlinker -install_name -Xlinker @rpath/libOpenBrowserCEF.dylib \
  -emit-module-path "$TEST_DIR/OpenBrowserCEF.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library -D OPENBROWSER_PIP_OVERLAY_HARNESS ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} "${OPENBROWSERCORE[@]}" -I "$TEST_DIR" -L "$TEST_DIR" -lOpenBrowserCEF \
  Sources/OpenBrowser/UI/PictureInPicture/PictureInPictureChrome.swift Sources/OpenBrowser/UI/PictureInPicture/PictureInPictureControls.swift \
  Sources/OpenBrowser/UI/PictureInPicture/ChromiumPictureInPictureSeal.swift Sources/OpenBrowser/Services/TestGesture.swift Sources/OpenBrowser/UI/Windows/InWindowPanel.swift \
  Tests/PictureInPictureSupport/AppServices.swift Tests/PictureInPictureOverlayTests.swift \
  -o "$TEST_DIR/pip-overlay-tests"
OPENBROWSER_DATA_DIR="$TEST_DIR" "$TEST_DIR/pip-overlay-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/pip-overlay-tests" "$OPENBROWSER_TEST_KEEP/"
