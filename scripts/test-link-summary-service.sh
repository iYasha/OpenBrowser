#!/bin/bash
# Production preview lifecycle against controlled fetch/model boundaries, no Chromium/model inference.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-link-summary-service.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -emit-module -emit-object -parse-as-library -module-name OpenBrowserCEF \
  Tests/LinkSummarySupport/OpenBrowserCEF.swift -emit-module-path "$TEST_DIR/OpenBrowserCEF.swiftmodule" -o "$TEST_DIR/OpenBrowserCEF.o"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} "${OPENBROWSERCORE[@]}" -I "$TEST_DIR" \
  "$TEST_DIR/OpenBrowserCEF.o" Sources/OpenBrowser/Services/Scheduler.swift Tests/Support/ManualScheduler.swift \
  Sources/OpenBrowser/Services/LinkSummaryFetch.swift Sources/OpenBrowser/Services/LinkSummaryImageFetch.swift Sources/OpenBrowser/Services/LinkSummaryService.swift Sources/OpenBrowser/UI/LinkSummaryPreview.swift Sources/OpenBrowser/UI/ReduceMotion.swift Sources/OpenBrowser/UI/LinkSummaryShareImage.swift \
  Tests/LinkSummarySupport/ModelAvailability.swift Tests/LinkSummaryFetchTests.swift Tests/LinkSummaryServiceTests.swift -o "$TEST_DIR/link-summary-service-tests"
"$TEST_DIR/link-summary-service-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/link-summary-service-tests" "$OPENBROWSER_TEST_KEEP/"
