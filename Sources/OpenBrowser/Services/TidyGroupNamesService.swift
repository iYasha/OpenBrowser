import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Give an automatic group its first topic name once the linked pages have titles.
@MainActor
final class TidyGroupNamesService {
    static let shared = TidyGroupNamesService()

    /// After the last change to a group: the link's title usually comes within a second of the ⌘-click.
    static let settle: TimeInterval = 1.0

    /// All the live tabs get the same deadline. A sleeping or unresponsive page contributes just its title.
    static let pageTimeout: TimeInterval = 6
    typealias ReadPage = (UUID, String, @escaping @MainActor (String?) -> Void) -> Void
    var readPage: ReadPage?

    @MainActor private final class Request {
        let askedTitle: String
        var excerpts: [UUID: String] = [:]
        var waiting: Set<UUID> = []
        var deadline: ScheduledWork?
        var task: Task<Void, Never>?

        init(askedTitle: String) { self.askedTitle = askedTitle }
        func cancel() {
            deadline?.cancel()
            task?.cancel()
        }
    }

    private var pending: [UUID: ScheduledWork] = [:]
    private var requests: [UUID: Request] = [:]
    /// Membership includes loading pages. Only titled tabs can supply model input or excerpts.
    private struct Input: Equatable {
        let members: [UUID]
        let siteNames: Set<String>
        let ids: [UUID]
        let tabs: [LinkGroupNames.Tab]
    }
    private var gaveNothing: [UUID: [UUID]] = [:]
    private let generate: @MainActor ([LinkGroupNames.Tab], String) async -> String?
    private let modelAvailable: @MainActor () -> Bool

    init(generate: @escaping @MainActor ([LinkGroupNames.Tab], String) async -> String? = { tabs, language in
        await TidyGroupNamesService.ask(tabs: tabs, language: language)
    }, modelAvailable: @escaping @MainActor () -> Bool = { TidyTabsService.shared.currentModelAvailable }) {
        self.generate = generate
        self.modelAvailable = modelAvailable
    }

    func cancelAll() {
        pending.values.forEach { $0.cancel() }
        pending.removeAll()
        requests.values.forEach { $0.cancel() }
        requests.removeAll()
        gaveNothing.removeAll()
    }

    /// The store saw link group `id` change: look at it once things settle.
    func groupChanged(_ id: UUID, store: SidebarStore) {
        guard store.settings.tidyGroupNames else { return }
        // Restart unfinished page reads, but never interrupt a model call to rename the same group.
        if requests[id]?.task == nil { requests.removeValue(forKey: id)?.cancel() }
        pending.removeValue(forKey: id)?.cancel()
        pending[id] = store.clock.after(Self.settle) { [weak self, weak store] in
            guard let self, let store else { return }
            self.pending[id] = nil
            self.look(id, store: store)
        }
    }

    private func input(for group: SidebarItem, store: SidebarStore) -> Input {
        let items = GroupAutoColor.tabs(in: group, item: store.item)
        let source = group.linkGroupSource.flatMap { store.item($0)?.tab?.url }
        let sites = LinkGroupNames.siteNames(urls: items.map { $0.tab?.url } + [source])
        let pages = items.compactMap { item -> (UUID, LinkGroupNames.Tab)? in
            guard let tab = item.tab else { return nil }
            let page = LinkGroupNames.Tab(title: tab.savedTitle, url: tab.url)
            return LinkGroupNames.hasTitle(page) ? (item.id, page) : nil
        }.prefix(LinkGroupNames.maximumTabs)
        return Input(members: items.map(\.id), siteNames: sites, ids: pages.map(\.0), tabs: pages.map(\.1))
    }

    private func look(_ id: UUID, store: SidebarStore) {
        guard requests[id] == nil, let folder = store.item(id), !store.isIncognito(item: id) else { return }
        let snapshot = input(for: folder, store: store)
        guard gaveNothing[id] != snapshot.members,
              LinkGroupNames.asks(enabled: store.settings.tidyGroupNames, modelAvailable: modelAvailable(),
                                  isLinkGroup: folder.isLinkGroup, title: folder.title, tabs: snapshot.tabs,
                                  siteNames: snapshot.siteNames),
              let asked = folder.title else { return }
        let request = Request(askedTitle: asked)
        requests[id] = request
        let start = { [weak self, weak store, weak request] in
            guard let self, let store, let request, self.requests[id] === request, request.task == nil else { return }
            request.deadline?.cancel()
            request.waiting.removeAll()
            self.generateName(for: id, request: request, snapshot: snapshot, store: store)
        }
        guard store.settings.groupNamePageText, let readPage else { return start() }
        request.waiting = Set(snapshot.ids)
        request.deadline = store.clock.after(Self.pageTimeout, start)
        for (tab, page) in zip(snapshot.ids, snapshot.tabs) {
            readPage(tab, page.url) { [weak request] markdown in
                guard let request, request.waiting.remove(tab) != nil else { return }
                request.excerpts[tab] = markdown
                if request.waiting.isEmpty { start() }
            }
        }
    }

    private func generateName(for id: UUID, request: Request, snapshot: Input, store: SidebarStore) {
        let language = Locale.preferredLanguages.first.flatMap { Locale(identifier: "en_US").localizedString(forLanguageCode: $0) } ?? "English"
        let generate = self.generate
        request.task = Task { @MainActor [weak self, weak store, weak request] in
            guard let self, let request, let store, !Task.isCancelled, self.requests[id] === request else { return }
            defer { if self.requests[id] === request { self.requests[id] = nil } }
            @MainActor func stillCurrent() -> Bool {
                guard let folder = store.item(id), !store.isIncognito(item: id) else { return false }
                return LinkGroupNames.canApply(enabled: store.settings.tidyGroupNames, isLinkGroup: folder.isLinkGroup,
                                               title: folder.title, askedTitle: request.askedTitle, siteNames: snapshot.siteNames)
            }
            guard stillCurrent(), self.modelAvailable(), let folder = store.item(id),
                  self.input(for: folder, store: store) == snapshot else { return }
            var input = snapshot.tabs
            if store.settings.groupNamePageText {
                for (index, tab) in snapshot.ids.enumerated() { input[index].markdown = request.excerpts[tab] }
            }
            let answer = await generate(input, language)
            guard !Task.isCancelled, self.requests[id] === request, stillCurrent() else { return }
            guard let name = answer.flatMap(LinkGroupNames.name) else {
                self.gaveNothing[id] = snapshot.members
                OpenBrowserLog.note("Tidy Group Names: no name for a link group (\(input.count) tabs)")
                return
            }
            self.gaveNothing[id] = nil
            store.nameLinkGroup(id, to: name)
            OpenBrowserLog.note("Tidy Group Names: named a link group (\(input.count) tabs, \(name.count) characters)")
        }
    }

    /// Long or unreadable excerpts must not cost a group its title-only suggestion.
    static func ask(tabs: [LinkGroupNames.Tab], language: String) async -> String? {
        if TidyTabsService.fakeModel { return fakeAnswer(tabs) }
        if tabs.contains(where: { $0.markdown != nil }), !Task.isCancelled,
           let name = try? await TidyGroupNamesModel.respond(instructions: LinkGroupNames.instructions(language: language, pageText: true),
                                                            prompt: LinkGroupNames.prompt(tabs: tabs, pageText: true)),
           LinkGroupNames.name(name) != nil { return name }
        guard !Task.isCancelled else { return nil }
        do {
            return try await TidyGroupNamesModel.respond(instructions: LinkGroupNames.instructions(language: language),
                                                         prompt: LinkGroupNames.prompt(tabs: tabs))
        } catch {
            if !(error is CancellationError) { OpenBrowserLog.note("Tidy Group Names: model generation failed") }
            return nil
        }
    }

    /// OPENBROWSER_TIDY_FAKE_MODEL=1: the first titled tab's title up to its first separator, so a test copy names groups
    /// without Apple Intelligence ("Fixture page" → "Fixture page").
    private static func fakeAnswer(_ tabs: [LinkGroupNames.Tab]) -> String? {
        let excerpts = tabs.filter { $0.markdown != nil }.count
        if excerpts > 0 { OpenBrowserLog.note("Tidy Group Names: using \(excerpts) page excerpts") }
        guard let title = tabs.first(where: LinkGroupNames.hasTitle)?.title else { return nil }
        return title.components(separatedBy: CharacterSet(charactersIn: "|–—-·:‹")).first?.trimmingCharacters(in: .whitespaces)
    }
}

/// The call to the Mac's own model: one fresh session per group, a one-field answer.
@MainActor
enum TidyGroupNamesModel {
    static func respond(instructions: String, prompt: String) async throws -> String {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            try Task.checkCancellation()
            let session = LanguageModelSession(instructions: instructions)
            let result = try await session.respond(to: prompt, generating: TidyGroupNameAnswer.self,
                                                   options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 32))
            return result.content.name
        }
        #endif
        throw CocoaError(.featureUnsupported)
    }
}

#if canImport(FoundationModels)
@available(macOS 26.0, *)
@Generable
struct TidyGroupNameAnswer {
    @Guide(description: "The folder's name: the topic, trip, task or project its tabs share, in one to three words")
    var name: String
}
#endif
