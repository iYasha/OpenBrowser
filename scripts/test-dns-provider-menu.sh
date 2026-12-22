#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-dns-menu.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/SecureDNS.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/L10n*.swift Sources/OpenBrowser/UI/Settings/DNSProviderMenu.swift \
  Tests/DNSProviderMenuTests.swift -o "$TEST_DIR/dns-menu-tests"
"$TEST_DIR/dns-menu-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/dns-menu-tests" "$OPENBROWSER_TEST_KEEP/"
