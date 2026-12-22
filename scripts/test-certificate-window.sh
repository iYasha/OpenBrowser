#!/bin/bash
# The Site Control Center's certificate sheet (#90): macOS's real sheet on real offscreen windows, no Chromium. A chain
# the sheet can't list opens none (crash-certificate-sheet-unreadable).
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-certificate-window-tests.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Sources/OpenBrowser/UI/Windows/CertificateWindow.swift Tests/CertificateWindowTests.swift \
  -o "$TEST_DIR/certificate-window-tests"
"$TEST_DIR/certificate-window-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/certificate-window-tests" "$OPENBROWSER_TEST_KEEP/"
