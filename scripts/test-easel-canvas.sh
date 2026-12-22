#!/bin/bash
# Easel canvas clicks: one click picks a text block, a double click edits it, Return/Escape end editing,
# Delete removes the picked block and its size pill follows a drag. Then EaselBrowser on its own: a saved
# Easel's colours in Peek, and again for the tab that takes it over with Peek's ⤢.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-easel-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
jobs="${OPENBROWSER_SWIFTC_JOBS:-$(sysctl -n hw.ncpu)}"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/UI/Easel/EaselCanvasView.swift Sources/OpenBrowser/UI/Easel/EaselCards.swift \
  Sources/OpenBrowser/UI/Windows/CaptureEditing.swift Sources/OpenBrowser/UI/Windows/CaptureEditor.swift \
  Tests/EaselCanvasSupport/AppServices.swift Tests/EaselCanvasSupport/TooltipServices.swift Tests/EaselCanvasTests.swift -o "$TEST_DIR/easel-tests"
"$TEST_DIR/easel-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/easel-tests" "$OPENBROWSER_TEST_KEEP/"

mkdir -p "$TEST_DIR/bridge"
cp Tests/EaselCanvasSupport/BrowserBridge.h "$TEST_DIR/bridge/"
cp Sources/OpenBrowserCEF/include/OpenBrowserCEF.h "$TEST_DIR/bridge/"
printf 'module OpenBrowserCEF { header "BrowserBridge.h" export * }\n' > "$TEST_DIR/bridge/module.modulemap"
xcrun clang -fobjc-arc -Wno-incomplete-implementation -Wno-protocol -Wno-objc-property-implementation \
  -I "$TEST_DIR/bridge" -c Tests/EaselCanvasSupport/BrowserBridge.m -o "$TEST_DIR/bridge.o"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} -j "$jobs" -module-cache-path "$TEST_DIR/cache" -I "$TEST_DIR/bridge" \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/Easel.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/L10n*.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/EaselResize.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/EaselObjects.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/EaselHistory.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/EaselSnap.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/EaselLinkMetadata.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/EaselToolbar.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/EaselTextBox.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/EaselSelection.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/EaselCanvas.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/EaselMakeSpace.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/EaselCaptureBar.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/EaselHover.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/EaselSizePill.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/SpaceTheme.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/ThemeOverlay.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/EaselTones.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/CleanURL.swift Sources/OpenBrowser/UI/Easel/EaselCanvasView.swift Sources/OpenBrowser/UI/Easel/EaselCards.swift \
  Sources/OpenBrowser/UI/Easel/EaselBrowser.swift Tests/EaselCanvasSupport/BrowserServices.swift Tests/EaselCanvasSupport/TooltipServices.swift \
  Tests/EaselBrowserTests.swift "$TEST_DIR/bridge.o" -o "$TEST_DIR/easel-browser-tests"
OPENBROWSER_DATA_DIR="$TEST_DIR/data" "$TEST_DIR/easel-browser-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/easel-browser-tests" "$OPENBROWSER_TEST_KEEP/"
