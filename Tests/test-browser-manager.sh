#!/bin/bash
# Compile the real manager against a deterministic bridge; no Chromium or profile I/O.
set -euo pipefail
cd "$(dirname "$0")/.."
MANAGER_SOURCE="${1:-Sources/OpenBrowser/Services/BrowserManager.swift}"
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-lifecycle-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name OpenBrowserCEF \
  Tests/BrowserManagerSupport/OpenBrowserCEF.swift -o "$TEST_DIR/libOpenBrowserCEF.dylib" -Xlinker -install_name -Xlinker @rpath/libOpenBrowserCEF.dylib \
  -emit-module-path "$TEST_DIR/OpenBrowserCEF.swiftmodule"
source scripts/harness-openbrowsercore.sh
# These two extensions must also compile against the harness's stub AppSettings and LinkTabPlacement.
C=Packages/OpenBrowserCore/Sources/OpenBrowserCore
S=Sources/OpenBrowser/Services
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} "${OPENBROWSERCORE[@]}" \
  -I "$TEST_DIR" -L "$TEST_DIR" -lOpenBrowserCEF -Xlinker -rpath -Xlinker @executable_path \
  "$C/LinkRouting.swift" "$C/LinkTabPlacement+Popups.swift" "$MANAGER_SOURCE" \
  "$S"/{PageLoading,FaviconCache,PageStyle,PageCloseAsk,BrowserManager+AskOnPage,AskOnPagePageSource}.swift \
  "$S"/{NowPlaying,NowPlayingArtwork,PageScript,Scheduler,DevToolsToggle,OpenBrowserLog,PageProbe,Persistence}.swift \
  "$S"/{CaptureAccess,SparePages,PageHistoryStore,WebKit/PageEngines,OnDeviceTranslator}.swift \
  "$S"/{BrowserManager+BlockedPopups,BrowserManager+Translation,BrowserManager+Reader}.swift \
  "$S"/{ToolbarSampler,PageCapture,PageCaptureFreezeOverlay}.swift Sources/OpenBrowser/Perf/Perf.swift \
  Tests/Support/ManualScheduler.swift Tests/BrowserManagerSupport/AppServices.swift Tests/BrowserManagerLifecycleTests.swift \
  -o "$TEST_DIR/lifecycle-tests"
# A data folder of its own: PageEngines keeps protected-media.json there, not in the real OpenBrowser's.
# Translate goes to Chromium as on macOS 14, so #310's calls reach its stand-in browser at once (Apple's on-device
# translation, #1201, is translate-on-device.scenario's).
OPENBROWSER_TEST_CHROMIUM_TRANSLATE=1 OPENBROWSER_DATA_DIR="$TEST_DIR/data" "$TEST_DIR/lifecycle-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/lifecycle-tests" "$OPENBROWSER_TEST_KEEP/"
