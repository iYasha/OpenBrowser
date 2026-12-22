#!/bin/bash
# Lazy WebKitContentBlocking and on-demand standard BlockLists loading in a fresh process.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-webkit-content-blocking.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
cat > "$TEST_DIR/OpenBrowserCEF.swift" <<'EOF'
import Foundation

public enum OpenBrowserCEFRuntime {
    public static func responds(to _: Selector) -> Bool { false }
    public static func setContentBlockingPausedHosts(_: [String]) {}
    public static func liveBrowserCount() -> Int { 0 }
    public static func synchronizeBundledNetworkFilter() {}
    public static func setBlockedDomains(_: [String]) {}
}
EOF
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name OpenBrowserCEF \
  "$TEST_DIR/OpenBrowserCEF.swift" -o "$TEST_DIR/libOpenBrowserCEF.dylib" \
  -Xlinker -install_name -Xlinker @rpath/libOpenBrowserCEF.dylib \
  -emit-module-path "$TEST_DIR/OpenBrowserCEF.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" -I "$TEST_DIR" -L "$TEST_DIR" -lOpenBrowserCEF \
  -Xlinker -rpath -Xlinker @executable_path \
  Sources/OpenBrowser/Services/Scheduler.swift \
  Sources/OpenBrowser/Services/BlockLists.swift \
  Sources/OpenBrowser/Services/WebKit/WebKitContentBlocking.swift \
  Tests/WebKitContentBlockingTests.swift -o "$TEST_DIR/webkit-content-blocking-tests"
OPENBROWSER_DATA_DIR="$TEST_DIR/data" \
  OPENBROWSER_STANDARD_YOUTUBE_LISTS="file://$TEST_DIR/standard-youtube.txt" \
  OPENBROWSER_STANDARD_POPUP_LISTS="file://$TEST_DIR/standard-popup.txt" \
  "$TEST_DIR/webkit-content-blocking-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/webkit-content-blocking-tests" "$OPENBROWSER_TEST_KEEP/"
