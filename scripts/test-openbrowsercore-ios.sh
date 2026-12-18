#!/bin/bash
# OpenBrowserCore builds for the iPhone too (iOS/OpenBrowser imports it): its sources type-check against the iPhone
# simulator SDK, so an API only macOS has, outside `#if os(macOS)`, fails here rather than on CI's
# iPhone build (ProcessExit, 7 Dec 2026). A pass is kept under the hash of the sources, this script
# and the compiler (build/openbrowsercore-ios-ok): an unchanged OpenBrowserCore costs nothing.
# OPENBROWSER_TEST_IOS_RECHECK=1 type-checks even when nothing changed. OPENBROWSER_CORE_IOS_SOURCES and OPENBROWSER_CORE_IOS_OK point it
# at other sources and another pass file (scripts/test-openbrowsercore-ios-check.sh).
set -euo pipefail
cd "$(dirname "$0")/.."
files=()
while IFS= read -r -d '' f; do files+=("$f"); done < <(find "${OPENBROWSER_CORE_IOS_SOURCES:-Packages/OpenBrowserCore/Sources/OpenBrowserCore}" -name '*.swift' -print0 | sort -z)
stamp="$( { cat "$0"; xcrun --sdk iphonesimulator swiftc --version 2>&1; xcrun --sdk iphonesimulator --show-sdk-version
  printf '%s\n' "${files[@]}"; cat "${files[@]}"; } | shasum | cut -c1-16)"
ok="${OPENBROWSER_CORE_IOS_OK:-build/openbrowsercore-ios-ok}"
if [ -z "${OPENBROWSER_TEST_IOS_RECHECK:-}" ] && [ "$(cat "$ok" 2>/dev/null)" = "$stamp" ]; then
  echo "OpenBrowserCore for iPhone: unchanged since it last type-checked"
  exit 0
fi
# Whole module: one frontend checks each declaration once. In batch jobs (-j 4) every job checked again the declarations
# its files use from the others: 135 s of CPU against 13, and 133 s on CI's three cores (8 Dec 2026).
xcrun --sdk iphonesimulator swiftc -typecheck -swift-version 5 -parse-as-library -suppress-warnings -module-name OpenBrowserCore \
  -target arm64-apple-ios17.0-simulator -wmo "${files[@]}"
mkdir -p "$(dirname "$ok")"
echo "$stamp" > "$ok.$$"
mv -f "$ok.$$" "$ok"
echo "OpenBrowserCore for iPhone: type-checks"
