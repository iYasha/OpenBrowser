#!/bin/bash
# The click catcher behind a Peek (PeekDimPanel) and the focus rule for page windows hung on OpenBrowser windows (ChromiumChildFocus).
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-peek-panel.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/PeekLayout.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/PeekControlLook.swift \
  Sources/OpenBrowser/UI/Windows/PeekDimPanel.swift \
  Sources/OpenBrowser/UI/Windows/ChromiumChildFocus.swift Tests/PeekDimPanelTests.swift \
  -o "$TEST_DIR/peek-panel-tests"
"$TEST_DIR/peek-panel-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/peek-panel-tests" "$OPENBROWSER_TEST_KEEP/"
