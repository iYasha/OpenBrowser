#!/bin/bash
# Persistent CommandBar SearchIndex reuse, slice invalidation, cached historyURLSet, and bounded top-K narrowing.
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/openbrowser-cmdbar-index.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
cat > "$TEST_DIR/OpenBrowserCEFStub.swift" <<'EOF'
import Foundation
public enum OpenBrowserCEFRuntime {
    nonisolated(unsafe) public static var stubHistoryRows: [[String: Any]] = []
    nonisolated(unsafe) public static var stubPreferences: [String: String] = [:]
    public static func loadState(ofProfile _: String?) -> Int { 0 }
    public static func preference(_ key: String, forProfile _: String?) -> String? { stubPreferences[key] }
    public static func setPreference(_ key: String, json: String, forProfile _: String?) -> Bool {
        stubPreferences[key] = json
        return true
    }
    public static func deleteHistoryURL(_: String, profilePath _: String?) -> Bool { true }
    public static func setExtensionEnabled(_: String, enabled _: Bool, profilePath _: String?) -> Bool { true }
    public static func searchHistory(_: String, profilePath _: String?, maxCount _: Int, completion: @escaping ([[String: Any]]) -> Void) {
        completion(stubHistoryRows)
    }
}
EOF
cat > "$TEST_DIR/ExtensionStoreStub.swift" <<'EOF'
import Foundation
// No on-device embedding model or browser in the ranking harness.
@MainActor final class SemanticHistoryService {
    static let shared = SemanticHistoryService()
    let generation = 0
    func search(_ query: String, profile: UUID?, done: @escaping @MainActor ([SemanticHistoryIndex.Hit]) -> Void) { done([]) }
}
final class ExtensionStore {
    struct Entry { let extensionID: String }
    struct Shares { func isShared(_: String) -> Bool { false } }
    static let shared = ExtensionStore()
    static let canShareData = false
    let shares = Shares()
    static func liveExtensionSettings(inProfile _: String) -> [String: Any]? { nil }
    func entries(inProfile _: String) -> [Entry] { [] }
    func setSharedOn(_: Entry, _: Bool) {}
}
EOF
xcrun swiftc -swift-version 5 -emit-module -emit-library -module-name OpenBrowserCEF \
  "$TEST_DIR/OpenBrowserCEFStub.swift" -o "$TEST_DIR/libOpenBrowserCEF.dylib" -Xlinker -install_name -Xlinker @rpath/libOpenBrowserCEF.dylib \
  -emit-module-path "$TEST_DIR/OpenBrowserCEF.swiftmodule"
source scripts/harness-openbrowsercore.sh
xcrun swiftc -swift-version 5 -parse-as-library ${OPENBROWSER_TEST_SWIFTC_FLAGS:-} \
  -I "$TEST_DIR" -L "$TEST_DIR" -lOpenBrowserCEF \
  "${OPENBROWSERCORE[@]}" Sources/OpenBrowser/Perf/Perf.swift \
  Sources/OpenBrowser/Services/Import/*.swift \
  Sources/OpenBrowser/Services/SidebarStore.swift Sources/OpenBrowser/Services/SidebarIntegrity.swift Sources/OpenBrowser/Services/Persistence.swift \
  Sources/OpenBrowser/Services/SettingsSyncService.swift Sources/OpenBrowser/Services/CloudSyncMirror.swift Sources/OpenBrowser/Services/CloudSyncTransport.swift Sources/OpenBrowser/Services/EaselFolder.swift Sources/OpenBrowser/Services/BundleDirectory.swift \
  Tests/Support/LegacyLiveFolderResults.swift Sources/OpenBrowser/Services/FaviconCache.swift Sources/OpenBrowser/Services/SafeStorage.swift Sources/OpenBrowser/App/EngineFramework.swift \
  Sources/OpenBrowser/Services/OpenBrowserLog.swift Sources/OpenBrowser/Services/Scheduler.swift \
  Sources/OpenBrowser/App/AppComposition.swift Sources/OpenBrowser/App/FeatureFlags.swift \
  Sources/OpenBrowser/App/KeyBindings.swift Sources/OpenBrowser/Services/KeyboardLayoutCharacters.swift \
  Sources/OpenBrowser/Services/SearchSuggestions.swift Sources/OpenBrowser/Services/ChromiumHistory.swift \
  Sources/OpenBrowser/Services/SearchEngines.swift Sources/OpenBrowser/Services/SuggestionEngine.swift Sources/OpenBrowser/Services/SemanticHistoryIndex.swift \
  "$TEST_DIR/ExtensionStoreStub.swift" \
  Tests/Support/ManualScheduler.swift Tests/CommandBarIndexTests.swift -o "$TEST_DIR/cmdbar-index-tests"
"$TEST_DIR/cmdbar-index-tests"
[ -z "${OPENBROWSER_TEST_KEEP:-}" ] || cp "$TEST_DIR/cmdbar-index-tests" "$OPENBROWSER_TEST_KEEP/"
