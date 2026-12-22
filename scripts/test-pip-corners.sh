#!/bin/bash
# Picture in Picture hover controls stay inside the window's rounded corners: the real controls in an off-screen window, no Chromium (#463).
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-pip-corners.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Sources/OpenBrowser/UI/PictureInPicture/PictureInPictureControls.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/L10n*.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/PictureInPictureLayout.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/PictureInPictureScrubber.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/PictureInPictureThrow.swift \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/PictureInPictureGesture.swift \
  Tests/PictureInPictureCornersTests.swift \
  -o "$TEST_DIR/pip-corners-tests"
"$TEST_DIR/pip-corners-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/pip-corners-tests" "$OPENBROWSER_TEST_KEEP/"
