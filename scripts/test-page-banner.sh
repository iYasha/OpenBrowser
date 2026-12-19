#!/bin/bash
# The banners over a page an agent touched (PageBannerView, UI audit D4): the header banner and the handoff banner in a
# view that is never shown, their words, buttons, colours in Light and Dark, and the handoff banner's rim. No CEF.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-page-banner.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/UI/Windows/PageBannerView.swift Sources/OpenBrowser/UI/Windows/HeaderOverrideBanner.swift \
  Sources/OpenBrowser/UI/ReduceTransparency.swift Tests/PageBannerSupport/TooltipServices.swift Tests/PageBannerViewTests.swift -o "$TEST_DIR/page-banner-tests"
"$TEST_DIR/page-banner-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/page-banner-tests" "$OPENBROWSER_TEST_KEEP/"
