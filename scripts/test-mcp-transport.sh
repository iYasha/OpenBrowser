#!/bin/bash
set -eo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-mcp-transport.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library $OPENBROWSER_TEST_SWIFTC_FLAGS \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPInputPlan.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPError.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPInputOutcome.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPScreenshot.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPStyles.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/BrowserHeaders.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/BrowserHeadersDNR.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPMock.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPSnapshot.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPSnapshotDiff.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPProtocol.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPHandoff.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPLines.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPCommandLine.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPCommandLineCompact.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPCommandLineInstall.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPSessionKeeper.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/DateComparison.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPAgentSetup.swift \
  Sources/OpenBrowser/Services/MCPCommandLineSetup.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPViewport.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPAgentLaunch.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPOnDemand.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPSession.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPAgents.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPAgentPresence.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPProfileAccess.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/AgentMarks.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/L10n*.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/MCPCleanProfile.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/ProcessExit.swift \
  Sources/OpenBrowser/Services/MCPListener.swift Sources/OpenBrowser/Services/MCPConnection.swift Sources/OpenBrowser/Services/MCPClientChannel.swift Tests/MCPTransportTests.swift -o "$TEST_DIR/mcp-tests"
"$TEST_DIR/mcp-tests"
python3 Tests/mcp_bridge_test.py "$TEST_DIR/mcp-tests"
python3 Tests/mcp_cli_test.py "$TEST_DIR/mcp-tests"
[ -z "$OPENBROWSER_TEST_KEEP" ] || cp "$TEST_DIR/mcp-tests" "$OPENBROWSER_TEST_KEEP/"
