#!/bin/bash
# OpenBrowser's global shortcut (Open Little Window from any app) with Chrome's global-shortcut handler installed after it
# (crash-global-hotkey-chrome-listener): real Carbon handlers and the event dispatcher, no Chromium.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-global-hotkey.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/KeyChord.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/GlobalShortcut.swift \
  Sources/OpenBrowser/Services/GlobalHotkey.swift \
  Sources/OpenBrowser/Services/KeyboardLayoutCharacters.swift \
  Tests/GlobalHotkeyTests.swift \
  -o "$TEST_DIR/global-hotkey-tests"
"$TEST_DIR/global-hotkey-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/global-hotkey-tests" "$OPENBROWSER_TEST_KEEP/"
