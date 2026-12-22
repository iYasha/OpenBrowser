#!/bin/bash
# The agent's cursor over the page (AgentCursor): its click-through panel leaves the window once it fades, even when
# nothing holds the cursor any more (#2213). Real AppKit windows off screen, no Chromium.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-agent-cursor.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name OpenBrowserCEF \
  Tests/AgentCursorSupport/OpenBrowserCEF.swift -o "$TEST_DIR/libOpenBrowserCEF.dylib" -Xlinker -install_name -Xlinker @rpath/libOpenBrowserCEF.dylib \
  -emit-module-path "$TEST_DIR/OpenBrowserCEF.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} "${OPENBROWSERCORE[@]}" -I "$TEST_DIR" -L "$TEST_DIR" -lOpenBrowserCEF \
  Sources/OpenBrowser/UI/Windows/AgentFace.swift Tests/AgentCursorSupport/AppServices.swift Tests/AgentCursorTests.swift \
  -o "$TEST_DIR/agent-cursor-tests"
"$TEST_DIR/agent-cursor-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/agent-cursor-tests" "$OPENBROWSER_TEST_KEEP/"
