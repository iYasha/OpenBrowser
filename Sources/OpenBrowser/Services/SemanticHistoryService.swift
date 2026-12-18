import Foundation
#if canImport(OpenBrowserCEF)
import OpenBrowserCEF
#endif

/// All database and Natural Language work runs on a single queue. Each batch
/// has to come back to the main actor for permission to schedule the next one.
@MainActor
final class SemanticHistoryService {
    static let shared = SemanticHistoryService()
    private weak var store: SidebarStore?
    private let queue = DispatchQueue(label: "io.github.iyasha.openbrowser.semantic-history", qos: .utility)
    private let directory = AppPaths.file("SemanticHistory")
    private var indices: [String: SemanticHistoryIndex] = [:]
    private(set) var generation = 0
    private var backfillGeneration = 0

    func start(store: SidebarStore) {
        self.store = store
        store.semanticHistoryChanged = { [weak self] in self?.changed($0) }
        changed(.settings)
    }

    private func index(for profile: UUID?) -> SemanticHistoryIndex? {
        guard let store, store.settings.semanticHistory else { return nil }
        let key = CommandBarProfileScope.key(profile)
        if let index = indices[key] { return index }
        let folder: String
        if let profile {
            guard let p = store.profiles.first(where: { $0.id == profile }) else { return nil }
            folder = p.directoryName
        } else {
            folder = "Default"
        }
        let index = SemanticHistoryIndex(file: directory.appendingPathComponent(key + ".sqlite"),
            history: AppPaths.chromiumCache.appendingPathComponent(folder).appendingPathComponent("History"))
        indices[key] = index
        return index
    }

    private func changed(_ change: SemanticHistory.Change) {
        guard let store else { return }
        if case .imported = change {
            if store.settings.semanticHistory { backfill(store) }
            return
        }
        generation &+= 1
        let folder = directory
        let open = Array(indices.values)
        if !store.settings.semanticHistory {
            backfillGeneration &+= 1
            indices.removeAll()
            queue.async {
                open.forEach { $0.close() }
                try? FileManager.default.removeItem(at: folder)
            }
            return
        }
        switch change {
        case .settings:
            let sites = store.settings.semanticHistoryExcludedSites
            for profile in [nil] + store.profiles.map({ Optional($0.id) }) {
                if let db = index(for: profile), !sites.isEmpty { queue.async { db.exclude(sites) } }
            }
            backfill(store)
        case .delete(let url, let profile):
            if let db = index(for: profile) { queue.async { db.remove(url) } }
        case .clear(let range):
            if range == .allTime { backfillGeneration &+= 1 }
            queue.async { open.forEach { $0.clear(range) } }
        case .removeProfile(let profile):
            let key = CommandBarProfileScope.key(profile)
            let db = indices.removeValue(forKey: key)
            queue.async {
                db?.close()
                try? FileManager.default.removeItem(at: folder.appendingPathComponent(key + ".sqlite"))
            }
        case .imported: break
        }
    }

    private func backfill(_ store: SidebarStore) {
        backfillGeneration &+= 1
        for profile in [nil] + store.profiles.map({ Optional($0.id) }) {
            guard let db = index(for: profile) else { continue }
            let key = CommandBarProfileScope.key(profile)
            let recent = store.history.values.filter { $0.visitCount > 0 && $0.profiles == [key] }
            queue.async { db.resetBackfill() }
            batch(db, entries: recent[...], cursor: .max, sites: store.settings.semanticHistoryExcludedSites, generation: backfillGeneration)
        }
    }

    private func batch(_ db: SemanticHistoryIndex, entries: ArraySlice<HistoryEntry>, cursor: Int64, sites: [String], generation: Int) {
        guard backfillGeneration == generation, indices.values.contains(where: { $0 === db }) else { return }
        queue.async {
            let next: Int64?
            if entries.isEmpty {
                next = db.backfill(before: cursor, excluding: sites)
            } else {
                db.backfill(Array(entries.prefix(32)), excluding: sites)
                next = cursor
            }
            guard let next else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in
                self?.batch(db, entries: entries.dropFirst(32), cursor: next, sites: sites, generation: generation)
            }
        }
    }

    #if canImport(OpenBrowserCEF)
    /// Never load a tab or refetch a URL. Recheck both the owner and document
    /// before evaluating in the isolated world and when accepting its reply.
    func visit(_ browser: OpenBrowserPage, url: String, profile: UUID?, current: @escaping @MainActor () -> Bool) {
        guard let store, let db = index(for: profile), !browser.isIncognito,
              SemanticHistory.allows(url, excluding: store.settings.semanticHistoryExcludedSites),
              let entry = store.history[url] else { return }
        let token = generation, navigation = browser.navigationStarts
        let valid = { [weak self, weak browser, weak store] in
            MainActor.assumeIsolated {
                guard let self, self.generation == token, let browser, let store, store.settings.semanticHistory,
                      browser.isCreated, !browser.isClosed, !browser.isIncognito, browser.currentURL == url,
                      browser.navigationStarts == navigation, browser.profilePath == store.profilePath(profile: profile),
                      store.history[url]?.profiles?.contains(CommandBarProfileScope.key(profile)) == true else { return false }
                return current()
            }
        }
        guard valid() else { return }
        queue.async { db.index(entry) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self, weak browser] in
            guard let browser, valid() else { return }
            let params = BrowserManager.jsonObjectString(["expression": AskOnPageContent.historyScript, "returnByValue": true])
            browser.evaluate(inIsolatedWorld: PageScript.world, params: params, ifCurrent: valid) { result, error in
                DispatchQueue.main.async {
                    guard error == nil, valid(), let page = AskOnPageContent.historyContext(result, expectedURL: url) else { return }
                    var visited = entry
                    if !page.title.isEmpty { visited.title = page.title }
                    let enriched = visited
                    self?.queue.async { db.index(enriched, description: page.description, text: page.text) }
                }
            }
        }
    }
    #endif

    func search(_ query: String, profile: UUID?, done: @escaping @MainActor ([SemanticHistoryIndex.Hit]) -> Void) {
        guard let store, let db = index(for: profile) else { return }
        let token = generation, sites = store.settings.semanticHistoryExcludedSites
        let history = store.history
        queue.async {
            let hits = db.search(query, history: history, excluding: sites, profile: profile)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == token else { return }
                done(hits)
            }
        }
    }
}
