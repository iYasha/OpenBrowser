#!/bin/bash
# KeyBindingRegistry's command list: built-in actions, live folder plugin commands and the user's
# shortcuts, on a keybindings.json of its own (OPENBROWSER_DATA_DIR). No window or Chromium.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-key-bindings.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/Perf/Perf.swift \
  Sources/OpenBrowser/App/KeyBindings.swift Sources/OpenBrowser/Services/KeyboardLayoutCharacters.swift \
  Sources/OpenBrowser/Services/Persistence.swift Sources/OpenBrowser/Services/OpenBrowserLog.swift \
  Tests/KeyBindingsTests.swift -o "$TEST_DIR/key-binding-tests"
mkdir -p "$TEST_DIR/data"
OPENBROWSER_DATA_DIR="$TEST_DIR/data" "$TEST_DIR/key-binding-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/key-binding-tests" "$OPENBROWSER_TEST_KEEP/"
