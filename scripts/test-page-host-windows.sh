#!/bin/bash
# The engine's page host window becomes a strip near its OpenBrowser window's top left without fighting the host's own layout
# (crash-page-host-layout-loop, #346, #1711): the real PageHostWindows on offscreen windows, no Chromium.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-page-host-windows.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name OpenBrowserCEF \
  Tests/PageHostWindowsSupport/OpenBrowserCEF.swift -o "$TEST_DIR/libOpenBrowserCEF.dylib" \
  -Xlinker -install_name -Xlinker @rpath/libOpenBrowserCEF.dylib \
  -emit-module-path "$TEST_DIR/OpenBrowserCEF.swiftmodule"
xcrun clang -c -fobjc-arc Tests/PageHostWindowsSupport/CatchException.m -o "$TEST_DIR/catch.o"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" -I "$TEST_DIR" -L "$TEST_DIR" -lOpenBrowserCEF \
  -import-objc-header Tests/PageHostWindowsSupport/CatchException.h "$TEST_DIR/catch.o" \
  Sources/OpenBrowser/UI/Windows/PageHostWindows.swift \
  Tests/PageHostWindowsTests.swift -o "$TEST_DIR/page-host-windows-tests"
"$TEST_DIR/page-host-windows-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/page-host-windows-tests" "$OPENBROWSER_TEST_KEEP/"
