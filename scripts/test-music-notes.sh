#!/bin/bash
# Note tint: real sprite pixels at 1x and 2x, without Chromium or an on-screen window.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-music-notes.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MusicNotes.swift Sources/OpenBrowser/UI/Sidebar/MusicNotesView.swift \
  Tests/MusicNotesViewTests.swift -o "$TEST_DIR/music-notes-tests"
"$TEST_DIR/music-notes-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/music-notes-tests" "$OPENBROWSER_TEST_KEEP/"
