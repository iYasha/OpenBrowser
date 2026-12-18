#!/bin/bash
# Page-top window dragging: cursor priority, event delivery, resize edges and child-window coordinates.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-window-grabber-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path "$TEST_DIR/cache" ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/PageTopDrag.swift \
  Sources/OpenBrowser/UI/Windows/WindowContentGrabber.swift Tests/WindowContentGrabberTests.swift \
  -o "$TEST_DIR/window-grabber-tests"
"$TEST_DIR/window-grabber-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/window-grabber-tests" "$OPENBROWSER_TEST_KEEP/"
