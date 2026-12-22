#!/bin/bash
# Live folder plugins: the real OpenBrowserPluginHost (JavaScriptCore, sandboxed) and the bundled GitHub,
# GitLab, Jira and Azure DevOps providers, driven through LiveFolderPluginProcess with made-up session responses.
set -euo pipefail
cd "$(dirname "$0")/.."
node Tests/github-checks.test.cjs
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-live-folder-plugins.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 Sources/OpenBrowserPluginHost/main.swift -framework JavaScriptCore -o "$TEST_DIR/OpenBrowserPluginHost"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" \
  Tests/LiveFolderPluginProcessTests.swift Tests/LiveFolderProviderTests.swift Tests/QuickActionScriptProcessTests.swift -o "$TEST_DIR/plugin-tests"
"$TEST_DIR/plugin-tests" "$TEST_DIR/OpenBrowserPluginHost"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/plugin-tests" "$OPENBROWSER_TEST_KEEP/"
