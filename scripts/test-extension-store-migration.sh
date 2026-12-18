#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-extension-migration.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name OpenBrowserCEF \
  Tests/ExtensionStoreSupport/OpenBrowserCEF.swift -o "$TEST_DIR/libOpenBrowserCEF.dylib" -Xlinker -install_name -Xlinker @rpath/libOpenBrowserCEF.dylib \
  -emit-module-path "$TEST_DIR/OpenBrowserCEF.swiftmodule"
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" \
  -I "$TEST_DIR" -L "$TEST_DIR" -lOpenBrowserCEF -Xlinker -rpath -Xlinker @executable_path \
  Sources/OpenBrowser/Services/Import/ExtensionImporter.swift Sources/OpenBrowser/Services/ExtensionStore.swift Sources/OpenBrowser/Services/ExtensionStore+Containers.swift \
  Tests/ExtensionStoreSupport/AppServices.swift Tests/ExtensionStoreMigrationTests.swift \
  -o "$TEST_DIR/extension-migration-tests"
OPENBROWSER_DATA_DIR="$TEST_DIR/data" "$TEST_DIR/extension-migration-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/extension-migration-tests" "$OPENBROWSER_TEST_KEEP/"
