#!/bin/bash
# AppKit code suggestions and isolated form checks, off screen without Chromium or real messages.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-autofill-heuristics.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Sources/OpenBrowser/App/AutoFillHeuristics.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/L10n*.swift Sources/OpenBrowser/App/VerificationField.swift Tests/AutoFillHeuristicsTests.swift \
  -o "$TEST_DIR/autofill-heuristics-tests"
"$TEST_DIR/autofill-heuristics-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/autofill-heuristics-tests" "$OPENBROWSER_TEST_KEEP/"
