#!/bin/bash
# The Dock tile plug-in's choice of picture (Sources/OpenBrowserDockTile, GitHub #1399), compiled beside OpenBrowserCore's decision, and
# the pictures a build ships in Contents/Resources/app-icons: the committed ones, and one that
# scripts/compile-layered-app-icons.sh draws for each layered pick without one (scripts/test-layered-app-icons.sh checks
# that it does).
set -euo pipefail
cd "$(dirname "$0")/.."
T="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-dock-tile.XXXXXX")"
trap 'rm -rf "$T"' EXIT
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/AppIconComposition.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/AppIconBundle.swift \
  Sources/OpenBrowserDockTile/OpenBrowserDockTilePlugIn.swift Tests/DockTilePlugInTests.swift \
  -o "$T/dock-tile-plugin-tests"
pictures=()
for f in resources/app-icons/*.png; do pictures+=("$(basename "$f" .png)"); done
pictures+=($(python3 scripts/make-layered-app-icons.py --list))
"$T/dock-tile-plugin-tests" "${pictures[@]}"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/AppIconComposition.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/AppIconBundle.swift \
  Sources/OpenBrowser/Services/AppIconManager.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/L10n*.swift Sources/OpenBrowser/Services/ChromiumDockTile.swift \
  Tests/AppIconDockImageTests.swift \
  -o "$T/app-icon-dock-image-tests"
"$T/app-icon-dock-image-tests" resources/app-icons/candy.png
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$T/dock-tile-plugin-tests" "$T/app-icon-dock-image-tests" "$OPENBROWSER_TEST_KEEP/"
