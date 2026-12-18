#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp/}openbrowser-dialog-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
# Carry the harness coverage and sanitizer modes through both compilers.
swift_flags=(-swift-version 5 -parse-as-library)
clang_flags=(-fobjc-arc)
for flag in ${OPENBROWSER_TEST_SWIFTC_FLAGS:-}; do
  swift_flags+=("$flag")
  case "$flag" in
    -profile-generate) clang_flags+=(-fprofile-instr-generate) ;;
    -profile-coverage-mapping) clang_flags+=(-fcoverage-mapping) ;;
    -sanitize=*) clang_flags+=("-f${flag#-}") ;;
  esac
done
xcrun swiftc "${swift_flags[@]}" \
  "${OPENBROWSERCORE[@]}" \
  Sources/OpenBrowser/UI/Colors.swift Sources/OpenBrowser/UI/BrandMark.swift \
  Sources/OpenBrowser/UI/Windows/DialogComponents.swift Sources/OpenBrowser/UI/Windows/AppDialog.swift Sources/OpenBrowser/UI/Windows/DialogClick.swift \
  Sources/OpenBrowser/Services/Scheduler.swift Sources/OpenBrowser/Services/ExtensionInstallPrompts.swift Sources/OpenBrowser/Services/PasswordSavePrompts.swift Tests/Support/ManualScheduler.swift \
  Tests/DialogTests.swift -o "$TEST_DIR/dialog-tests"
"$TEST_DIR/dialog-tests"
xcrun clang++ -std=c++17 "${clang_flags[@]}" -Iengine/chromium -framework AppKit \
  engine/chromium/openbrowser/page_dialog_sheet.mm Tests/PageDialogSheetTests.mm -o "$TEST_DIR/page-dialog-sheet-tests"
"$TEST_DIR/page-dialog-sheet-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/dialog-tests" "$TEST_DIR/page-dialog-sheet-tests" "$OPENBROWSER_TEST_KEEP/"
