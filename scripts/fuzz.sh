#!/bin/bash
# Mutated copies of the importer fixtures through their parsers, under AddressSanitizer
# (Tests/FuzzTests.swift). OPENBROWSER_FUZZ_ITERATIONS (default 20000) and OPENBROWSER_FUZZ_SEED; a crash
# leaves its input in build/fuzz/crash-input.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d /tmp/openbrowser-fuzz.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
mkdir -p build/fuzz
xcrun swiftc -swift-version 5 -parse-as-library -sanitize=address -g \
  Packages/OpenBrowserCore/Sources/OpenBrowserCore/*.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/Perf/*.swift Packages/OpenBrowserCore/Sources/OpenBrowserCore/Design/*.swift Sources/OpenBrowser/Perf/Perf.swift \
  Sources/OpenBrowser/Services/Import/*.swift \
  Sources/OpenBrowser/Services/SidebarStore.swift Sources/OpenBrowser/Services/SidebarIntegrity.swift Sources/OpenBrowser/Services/Persistence.swift \
  Sources/OpenBrowser/Services/FaviconCache.swift \
  Sources/OpenBrowser/Services/SafeStorage.swift Sources/OpenBrowser/App/EngineFramework.swift Sources/OpenBrowser/Services/OpenBrowserLog.swift Sources/OpenBrowser/Services/Scheduler.swift \
  Tests/FuzzTests.swift -o "$TEST_DIR/fuzz"
OPENBROWSER_FUZZ_OUT="$PWD/build/fuzz" "$TEST_DIR/fuzz"
