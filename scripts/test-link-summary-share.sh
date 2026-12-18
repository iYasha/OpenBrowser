#!/bin/bash
# 5-Second Previews' Copy as Image (LinkSummaryShareImage) against Arc's own copy.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-link-summary-share.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/LinkSummaryCard.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/LinkSummaryShareBitmap.swift Sources/OpenBrowser/UI/LinkSummaryShareImage.swift \
  Tests/LinkSummaryShareImageTests.swift -o "$TEST_DIR/link-summary-share-tests"
"$TEST_DIR/link-summary-share-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/link-summary-share-tests" "$OPENBROWSER_TEST_KEEP/"
