#!/bin/bash
# 5-Second Previews' card window (LinkSummaryPanel, LinkSummaryCardView) off screen, with a stub service.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-link-summary-panel.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/Services/Scheduler.swift Sources/OpenBrowser/UI/LinkSummaryPreview.swift Sources/OpenBrowser/UI/LinkSummaryShareImage.swift Sources/OpenBrowser/UI/ReduceMotion.swift \
  Tests/LinkSummarySupport/LinkSummaryServiceStub.swift Tests/LinkSummaryPanelTests.swift -o "$TEST_DIR/link-summary-panel-tests"
"$TEST_DIR/link-summary-panel-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/link-summary-panel-tests" "$OPENBROWSER_TEST_KEEP/"
