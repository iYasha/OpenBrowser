#!/bin/bash
# Production card/request ownership and FoundationModels adapter; --real-model explicitly runs synthetic on-device samples.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-ask-service.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
C=Packages/OpenBrowserCore/Sources/OpenBrowserCore
# Compile these exact command paths against the narrow window/browser/clipboard seams.
# No copied routing logic or production test hook is needed to exercise MWC's integration.
python3 - "$TEST_DIR/SelectionWindow+Production.swift" <<'PYCODE'
from pathlib import Path
import sys
source = "".join(Path(f"Sources/OpenBrowser/UI/Windows/MainWindowController{part}.swift").read_text() for part in ("", "+PageWindows"))
def between(start, end):
    begin = source.index(start)
    return source[begin:source.index(end, begin)]
callback = between("        overlay.onFindQueryChange = { [weak self] query in", "        browsers.windowID = session.id")
methods = [between("    func useSelectionForFind() {", "    /// Arc's (and Chrome's) Edit ▸ Find ▸ Jump to Selection"),
           between("    func showFindBar(focus: Bool = true) {", "    func hideFindBar() {"),
           between("    func find(_ q: String, forward: Bool) {", "    /// Ask on Page or the plain find bar"),
           between("    func findPanelFrame(page: NSRect) -> NSRect {", "    /// Attaches the visible tabs").replace("func findPanelFrame", "func measuredFindPanelFrame")]
Path(sys.argv[1]).write_text("import AppKit\n\n@MainActor extension SelectionWindow {\n"
    + "    func wireProductionQueryCallback() {\n" + callback + "    }\n" + "\n".join(methods) + "}\n")
PYCODE
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  "${OPENBROWSERCORE[@]}" \
  Sources/OpenBrowser/Services/AskOnPageService.swift Sources/OpenBrowser/Services/Scheduler.swift \
  Sources/OpenBrowser/UI/AskOnPageCard.swift Sources/OpenBrowser/UI/Overlays.swift Sources/OpenBrowser/UI/Windows/PeekInWindowHost.swift Sources/OpenBrowser/UI/ReduceMotion.swift Sources/OpenBrowser/UI/AppKitControls.swift \
  Tests/Support/ManualScheduler.swift Sources/OpenBrowser/Services/AskOnPagePageSource.swift Tests/AskOnPageSupport/BrowserServices.swift Tests/AskOnPageSupport/AppServices.swift Tests/AskOnPageSupport/CardServices.swift \
  "$TEST_DIR/SelectionWindow+Production.swift" Tests/AskOnPageSelectionTests.swift Tests/FindBarButtonHarnessTests.swift Tests/FindBarInWindowHarnessTests.swift Tests/LinkPreviewBubbleHarnessTests.swift \
  Tests/AskOnPageControllerTests.swift Tests/AskOnPageServiceTests.swift -o "$TEST_DIR/ask-service-tests"
"$TEST_DIR/ask-service-tests" "$@"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/ask-service-tests" "$OPENBROWSER_TEST_KEEP/"
