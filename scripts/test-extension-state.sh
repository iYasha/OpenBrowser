#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-extension-state.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} Sources/OpenBrowser/Services/Import/ExtensionImporter.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/ExtensionIcons.swift \
  Tests/ExtensionStateTests.swift -o "$TEST_DIR/extension-state-tests"
"$TEST_DIR/extension-state-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/extension-state-tests" "$OPENBROWSER_TEST_KEEP/"
