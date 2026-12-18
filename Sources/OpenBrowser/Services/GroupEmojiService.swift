import AppKit
import Foundation

/// Settings ▸ Max ▸ "Add emoji to new tab groups" (GroupEmoji decides): after each change to the sidebar or the settings,
/// and when a tab goes to another site, it looks for a group in Today that now first holds tabs from two or more sites,
/// asks the Mac's Apple Intelligence model for one emoji from the group's tab titles, and saves it as the group's icon, as
/// Change Icon… saves an emoji. Groups in an incognito window are left alone, as Tidy Tabs leaves them.
@MainActor
final class GroupEmojiService {
    static let shared = GroupEmojiService(model: TidyTabsService.fakeModel ? FakeGroupEmoji() : AppleIntelligenceGroupEmoji())

    /// A page reports its title after its address: the titles are read this long after the group first holds two sites.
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
        for group in groups where GroupEmoji.restoreLogo(group, item: store.item, enabled: active) {
            // Finish the current sidebar edit before changing its icon. Recheck in case a user picked one.
            Task { @MainActor [weak store, id = group.id] in
                guard let store, let current = store.item(id),
                      GroupEmoji.restoreLogo(current, item: store.item, enabled: store.settings.folderCards && store.settings.groupEmoji),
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
        let model = self.model
        asking[id] = Task { @MainActor [weak self, weak store] in
            let emoji = await model.emoji(titles: titles)
            guard let self, let store, !Task.isCancelled else { return }
            self.asking[id] = nil
            // Still wanted when the answer comes: no icon picked meanwhile, the switches and Apple Intelligence still on.
            guard let emoji, self.wanted(id, store: store, available: TidyTabsService.shared.currentModelAvailable),
                  store.item(id)?.isLinkGroup == link,
                  let key = favicons.importCustomIcon(.emoji(emoji), automaticLinkEmoji: link) else { return }
            store.setGroupIcon(key, for: id)
            let sites = store.item(id).map { GroupAutoColor.sites(of: $0, item: store.item).count } ?? 0
            OpenBrowserLog.note("Group emoji: a group with tabs from \(sites) sites got its emoji (\(titles.count) titles)")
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
