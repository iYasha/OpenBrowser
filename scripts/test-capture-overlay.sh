#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-capture-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name OpenBrowserCEF \
  Tests/BrowserManagerSupport/OpenBrowserCEF.swift -o "$TEST_DIR/libOpenBrowserCEF.dylib" -Xlinker -install_name -Xlinker @rpath/libOpenBrowserCEF.dylib \
  -emit-module-path "$TEST_DIR/OpenBrowserCEF.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} -I "$TEST_DIR" -L "$TEST_DIR" -lOpenBrowserCEF \
  -Xlinker -rpath -Xlinker @executable_path \
  "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/Perf/Perf.swift \
  Sources/OpenBrowser/App/KeyBindings.swift Sources/OpenBrowser/Services/KeyboardLayoutCharacters.swift \
  Sources/OpenBrowser/Services/Persistence.swift Sources/OpenBrowser/Services/OpenBrowserLog.swift Sources/OpenBrowser/Services/PageScript.swift \
  Sources/OpenBrowser/UI/Windows/CaptureOverlay.swift Sources/OpenBrowser/UI/Windows/CaptureEditing.swift Sources/OpenBrowser/UI/Windows/MainWindowController+Capture.swift \
  Sources/OpenBrowser/UI/Windows/LittleWindowController+Capture.swift Sources/OpenBrowser/Services/PageCapture.swift Sources/OpenBrowser/Services/PageCaptureFreezeOverlay.swift \
  Tests/CaptureOverlaySupport/AppServices.swift Tests/CaptureOverlayTests.swift -o "$TEST_DIR/capture-tests"
OPENBROWSER_DATA_DIR="$TEST_DIR/data" "$TEST_DIR/capture-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/capture-tests" "$OPENBROWSER_TEST_KEEP/"
