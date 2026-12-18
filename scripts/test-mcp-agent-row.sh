#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-mcp-agent-row.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" \
  Sources/OpenBrowser/UI/Settings/SettingsKit.swift \
  Sources/OpenBrowser/UI/Settings/AnsweredAgentRow.swift \
  Tests/MCPAgentRowTests.swift -o "$TEST_DIR/mcp-agent-row-tests"
"$TEST_DIR/mcp-agent-row-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/mcp-agent-row-tests" "$OPENBROWSER_TEST_KEEP/"
