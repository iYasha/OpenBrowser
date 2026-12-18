import AppKit
import Foundation

/// Ask once for each new link group or newly mixed regular group. Skip incognito windows.
@MainActor
final class GroupEmojiService {
    static let shared = GroupEmojiService(model: TidyTabsService.fakeModel ? FakeGroupEmoji() : AppleIntelligenceGroupEmoji())

    /// Give new pages time to report their titles.
    static let delay: TimeInterval = 2

    private let model: GroupEmojiModel
    private var watch = GroupEmoji.Watch()
    private var wasEnabled: Bool?
    private var waits: [UUID: ScheduledWork] = [:]
    private var asking: [UUID: Task<Void, Never>] = [:]

    init(model: GroupEmojiModel) { self.model = model }

    func sidebarChanged(store: SidebarStore, favicons: FaviconCache) {
        let s = store.settings, available = TidyTabsService.shared.modelAvailable
        let active = s.folderCards && s.groupEmoji
        guard active || wasEnabled != active else { return }
        wasEnabled = active
        let canAsk = active && available
        let groups = store.items.values.filter {
            $0.isFolder && !$0.isLiveFolder && (canAsk || $0.groupIconKey?.hasPrefix(GroupEmoji.linkEmojiPrefix) == true)
                && !store.isIncognito(item: $0.id)
        }
        for group in groups where GroupEmoji.restoreLogo(group, enabled: active) {
            // Finish the current sidebar edit before changing its icon. Recheck in case a user picked one.
            Task { @MainActor [weak store, id = group.id] in
                guard let store, let current = store.item(id),
                      GroupEmoji.restoreLogo(current, enabled: store.settings.folderCards && store.settings.groupEmoji),
                      let old = store.chooseGroupIcon(.logo, for: id) else { return }
                favicons.removeCustomIcon(old)
            }
        }
        let ask = watch.groupsToAsk(groups, item: store.item, cards: s.folderCards, enabled: s.groupEmoji, available: available)
        guard canAsk else { cancelAll(); return }
        for id in Set(waits.keys).union(asking.keys) where !wanted(id, store: store, available: available) {
            waits.removeValue(forKey: id)?.cancel()
            asking.removeValue(forKey: id)?.cancel()
        }
        for id in ask {
            waits[id] = store.clock.after(Self.delay) { [weak self, weak store] in
                guard let self, let store else { return }
                self.waits[id] = nil
                self.ask(id, store: store, favicons: favicons)
            }
        }
    }

    private func ask(_ id: UUID, store: SidebarStore, favicons: FaviconCache) {
        guard wanted(id, store: store, available: TidyTabsService.shared.currentModelAvailable), let group = store.item(id) else { return }
        let titles = GroupEmoji.titles(of: group, item: store.item)
        guard !titles.isEmpty else { return }
        let link = group.isLinkGroup
        let site = GroupEmoji.faviconSite(of: group, item: store.item)
        let model = self.model
        asking[id] = Task { @MainActor [weak self, weak store] in
            let choice = await model.icon(titles: titles, faviconSite: site)
            guard let self, let store, !Task.isCancelled else { return }
            self.asking[id] = nil
            // Still wanted when the answer comes: no icon picked meanwhile, the switches and Apple Intelligence still on.
            guard let choice, self.wanted(id, store: store, available: TidyTabsService.shared.currentModelAvailable),
                  store.item(id)?.isLinkGroup == link else { return }
            guard case .emoji(let emoji) = choice else {
                OpenBrowserLog.note("Group emoji: kept the site icon for a link group")
                return
            }
            guard let key = favicons.importCustomIcon(.emoji(emoji), automaticLinkEmoji: link) else { return }
            store.setGroupIcon(key, for: id)
            let sites = store.item(id).map { GroupAutoColor.sites(of: $0, item: store.item).count } ?? 0
            let source = sites == 1 ? "1 site" : "\(sites) sites"
            OpenBrowserLog.note("Group emoji: a group with tabs from \(source) got its emoji (\(titles.count) titles)")
        }
    }

    private func wanted(_ id: UUID, store: SidebarStore, available: Bool) -> Bool {
        guard let group = store.item(id), !store.isIncognito(item: id) else { return false }
        let s = store.settings
        return GroupEmoji.asks(group, item: store.item, sites: GroupAutoColor.sites(of: group, item: store.item).count,
                               cards: s.folderCards, enabled: s.groupEmoji,
                               available: available, askedBefore: false)
    }

    private func cancelAll() {
        waits.values.forEach { $0.cancel() }
        asking.values.forEach { $0.cancel() }
        waits.removeAll()
        asking.removeAll()
    }
}
