#!/bin/bash
# ⌘Z in the command bar undoes what was typed past its inline completion (#809): a real NSTextField off screen, no Chromium.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-field-typing-undo.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/TypingUndoSteps.swift Sources/OpenBrowser/UI/CommandBar/FieldTypingUndo.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/L10n*.swift Tests/FieldTypingUndoTests.swift \
  -o "$TEST_DIR/field-typing-undo-tests"
"$TEST_DIR/field-typing-undo-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/field-typing-undo-tests" "$OPENBROWSER_TEST_KEEP/"
