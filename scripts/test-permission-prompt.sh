#!/bin/bash
# The one permission prompt (PermissionPromptView) and the card that hosts it over a page without site controls
# (PermissionCardView), in Light and Dark: its question, badge, button colours and keys. No CEF or visible window.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-permission-prompt.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/UI/Colors.swift Sources/OpenBrowser/UI/RoundedMask.swift Sources/OpenBrowser/UI/Windows/PermissionPromptView.swift \
  Tests/PermissionPromptViewTests.swift -o "$TEST_DIR/permission-prompt-tests"
"$TEST_DIR/permission-prompt-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/permission-prompt-tests" "$OPENBROWSER_TEST_KEEP/"
