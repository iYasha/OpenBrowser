#!/bin/bash
# Max ▸ Notify Me: the production service and notifier, with a manual clock, a scripted site and a scripted model.
# --real also asks the Mac's own model (needs Apple Intelligence) to judge recorded page changes and prints its score,
# then the score on Tests/PageWatchHeldOutCases.swift's cases (written apart from the recorded ones; never fails).
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-page-watch.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
SUPPORT=(Sources/OpenBrowser/Perf/Perf.swift Sources/OpenBrowser/Services/Persistence.swift Sources/OpenBrowser/Services/OpenBrowserLog.swift
         Sources/OpenBrowser/Services/Scheduler.swift Sources/OpenBrowser/Services/PageWatchService.swift)
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" "${SUPPORT[@]}" Sources/OpenBrowser/Services/PageWatchNotifier.swift Sources/OpenBrowser/Services/SystemNotificationCenter.swift \
  Tests/Support/ManualScheduler.swift \
  Tests/PageWatchServiceTests.swift -o "$TEST_DIR/page-watch-tests"
"$TEST_DIR/page-watch-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/page-watch-tests" "$OPENBROWSER_TEST_KEEP/"
if [ "${1:-}" = "--real" ]; then
  HELD_OUT=Tests/PageWatchHeldOutCases.swift
  if [ ! -f "$HELD_OUT" ]; then
    HELD_OUT="$TEST_DIR/PageWatchHeldOutCases.swift"
    echo 'extension PageWatchModelTests { static let heldOutCases: [Case] = [] }' > "$HELD_OUT"
  fi
  xcrun swiftc -swift-version 5 -parse-as-library \
    "${OPENBROWSERCORE[@]}" "${SUPPORT[@]}" Sources/OpenBrowser/Services/PageWatchModel.swift \
    Tests/PageWatchModelTests.swift "$HELD_OUT" -o "$TEST_DIR/page-watch-model-tests"
  "$TEST_DIR/page-watch-model-tests"
fi
