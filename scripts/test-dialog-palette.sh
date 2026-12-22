#!/bin/bash
# The sheets drawn outside AppDialog (the profile dialogs, Edit Pinned URL) in Light and Dark: the card, the one text
# field, the one accent (Tests/DialogPaletteTests.swift).
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp/}openbrowser-dialog-palette-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" \
  Sources/OpenBrowser/UI/Colors.swift Sources/OpenBrowser/UI/BrandMark.swift \
  Sources/OpenBrowser/UI/Windows/DialogComponents.swift Sources/OpenBrowser/UI/Windows/AppDialog.swift Sources/OpenBrowser/UI/Windows/DialogClick.swift \
  Sources/OpenBrowser/UI/Windows/EditPinnedURLDialog.swift Sources/OpenBrowser/UI/Windows/NewProfileDialog.swift Sources/OpenBrowser/App/L10nText.swift \
  Sources/OpenBrowser/UI/Windows/ProfileDialogs.swift \
  Tests/DialogPaletteTests.swift -o "$TEST_DIR/dialog-palette-tests"
"$TEST_DIR/dialog-palette-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/dialog-palette-tests" "$OPENBROWSER_TEST_KEEP/"
