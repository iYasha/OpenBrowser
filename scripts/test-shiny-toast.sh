#!/bin/bash
# The toast's own layers (ShinyToast) in a window that is never ordered in: cut by a narrow window, its text ends in "…"
# before its buttons; whole again in a wide one, its text drawn as before. No Chromium or visible window.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-shiny-toast.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/UI/Windows/ShinyToast.swift Sources/OpenBrowser/Services/TestGesture.swift Sources/OpenBrowser/UI/Windows/InWindowPanel.swift Sources/OpenBrowser/UI/ReduceMotion.swift \
  Tests/ShinyToastTests.swift -o "$TEST_DIR/shiny-toast-tests"
"$TEST_DIR/shiny-toast-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/shiny-toast-tests" "$OPENBROWSER_TEST_KEEP/"
