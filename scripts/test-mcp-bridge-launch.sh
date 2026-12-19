#!/bin/bash
# `OpenBrowser --mcp` reaches main inside an agent's sandbox (Tests/MCPBridgeLaunchTests.swift, crash-mcp-bridge-sandboxed-launch).
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-mcp-launch-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
extra_flags=${OPENBROWSER_TEST_SWIFTC_FLAGS:-}
read -r -a swift_flags <<< "-swift-version 5 -parse-as-library ${extra_flags//$'\n'/ }"
xcrun swiftc "${swift_flags[@]}" \
  Tests/MCPBridgeLaunchTests.swift -o "$TEST_DIR/mcp-bridge-launch-tests"
SDKROOT="${SDKROOT:-$(xcrun --sdk macosx --show-sdk-path)}" "$TEST_DIR/mcp-bridge-launch-tests" "$PWD"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/mcp-bridge-launch-tests" "$OPENBROWSER_TEST_KEEP/"
