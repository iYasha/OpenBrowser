#!/bin/bash
# Actual store/settings/model notification boundaries, real per-window service and controlled browser/provider.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-ask-lifecycle.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-openbrowsercore.sh
python3 - "$TEST_DIR/ProductionMaxSwitch.swift" <<'PYMAX'
from pathlib import Path
import sys
source = Path("Sources/OpenBrowser/UI/Settings/MaxPane.swift").read_text()
assignments = [line.strip() for line in source.splitlines() if line.strip().startswith("store.settings.") and line.strip().endswith(" = on")]
assert len(assignments) == 12  # includes Tidy Group Names and its page text option
assert "store.settings.groupNamePageText = on" in assignments
Path(sys.argv[1]).write_text("@MainActor func applyProductionMaxSwitch(_ store: SidebarStore, _ on: Bool) {\n" + "\n".join(assignments) + "\n}\n")
PYMAX
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/Perf/Perf.swift \
  Sources/OpenBrowser/Services/Import/*.swift Sources/OpenBrowser/Services/SidebarStore.swift Sources/OpenBrowser/Services/SidebarIntegrity.swift \
  Sources/OpenBrowser/Services/Persistence.swift Tests/Support/LegacyLiveFolderResults.swift Sources/OpenBrowser/Services/FaviconCache.swift \
  Sources/OpenBrowser/Services/SafeStorage.swift Sources/OpenBrowser/App/EngineFramework.swift Sources/OpenBrowser/Services/OpenBrowserLog.swift Sources/OpenBrowser/Services/Scheduler.swift \
  Sources/OpenBrowser/Services/TidyTabsService.swift Sources/OpenBrowser/Services/TidyTabsModel.swift Sources/OpenBrowser/Services/AskOnPageService.swift \
  Tests/Support/ManualScheduler.swift Sources/OpenBrowser/Services/AskOnPagePageSource.swift Tests/AskOnPageSupport/BrowserServices.swift \
  Tests/AskOnPageSupport/RealStoreServices.swift "$TEST_DIR/ProductionMaxSwitch.swift" Tests/AskOnPageLifecycleTests.swift -o "$TEST_DIR/ask-lifecycle-tests"
"$TEST_DIR/ask-lifecycle-tests" "$@"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/ask-lifecycle-tests" "$OPENBROWSER_TEST_KEEP/"
