import Foundation

/// Settings ▸ Max ▸ Add emoji to new tab groups. A group in Today can get an emoji from its tab titles.
/// Automatic link groups return to a site logo when their tabs share one site again.
public enum GroupEmoji {
    public static let responseTokenLimit = 32
    /// Distinguish generated link icons from an emoji picked in Change Icon…, even after a restart.
    public static let linkEmojiPrefix = TabCustomIcon.emojiPrefix + "link-"

    public static func restoreLogo(_ group: SidebarItem, item: (UUID) -> SidebarItem?, enabled: Bool) -> Bool {
        group.isLinkGroup && group.groupIconKey?.hasPrefix(linkEmojiPrefix) == true
            && (!enabled || GroupAutoColor.sites(of: group, item: item).count < 2)
    }

    /// The model's instructions. The titles come in the prompt, one line each, so a title cannot add an instruction.
    public static let instructions = """
    You pick one emoji for a group of tabs in a web browser. You get the titles of the tabs in the group, one per line. \
    Answer with the one emoji that best shows what the tabs have in common.
    """

    /// What the model gets: the titles of the group's tabs in sidebar order, the name a person gave a tab first, each on
    /// one line, as many and as long as GroupAutoColor's. A tab with no page or no title yet gives none, so no address
    /// goes in. Unlike `GroupAutoColor.titles`, a control character becomes a space too (`line`).
    public static func titles(of group: SidebarItem, item: (UUID) -> SidebarItem?) -> [String] {
        let length = GroupAutoColor.titleLength
        let titles = GroupAutoColor.tabs(in: group, item: item).compactMap { t -> String? in
            guard let tab = t.tab, !t.isEmptyTab else { return nil }
            let title = line(t.title.flatMap { $0.isEmpty ? nil : $0 } ?? tab.savedTitle)
            return title.isEmpty ? nil : TidyTitles.clip(title, length, bytes: length * 4)
        }
        return Array(titles.prefix(GroupAutoColor.maximumTitles))
    }

    public static func prompt(titles: [String]) -> String {
        (["Tab titles:"] + titles.map { "- " + $0 }).joined(separator: "\n")
    }

    /// A group in Today that shows an icon of its own on cards. A live folder and a Tidy Tabs group keep their glyph, and a
    /// Tidy Tabs group's menu has no Change Icon… for a person to replace it. A folder in Pinned shows its first tab's logo
    /// on cards but is no new tab group, so it takes one only once it is let go in Today. Site icons on folders doesn't
    /// count: this switch is a pick of its own, and its emoji shows with that one off, as a picked icon does.
    public static func takes(_ group: SidebarItem, item: (UUID) -> SidebarItem?, cards: Bool) -> Bool {
        guard GroupIcon.shown(group, item: item, cards: cards) != .folder,
              case .today? = GroupIcon.section(of: group, item: item) else { return false }
        return true
    }

    /// Whether OpenBrowser asks for the group's emoji: on cards, with the switch on and Apple Intelligence available, for a group
    /// that takes one (`takes`), has no icon, holds tabs from two or more sites, and was not asked about before.
    public static func asks(_ group: SidebarItem, item: (UUID) -> SidebarItem?, sites: Int, cards: Bool, enabled: Bool,
                            available: Bool, askedBefore: Bool) -> Bool {
        cards && enabled && available && !askedBefore && takes(group, item: item, cards: cards)
            && group.groupIconKey == nil && sites >= 2
    }

    /// The first emoji in the model's answer, a flag, a keycap or a joined sequence whole; nil for an answer with none.
    public static func emoji(in answer: String) -> String? {
        answer.first(where: isEmoji).map(String.init)
    }

    /// An emoji as shown: a picture by default, or a flag, a keycap or a joined sequence. A plain digit is not one.
    static func isEmoji(_ c: Character) -> Bool {
        guard let first = c.unicodeScalars.first else { return false }
        return first.properties.isEmojiPresentation || (first.properties.isEmoji && c.unicodeScalars.count > 1)
    }

    /// Regular groups get one chance when they first become mixed after launch. Link groups follow their
    /// current sites, including when restored from disk or when a second site joins again.
    public struct Watch: Sendable {
        /// nil while the rule cannot act.
        private var seen: Set<UUID>?

        public init() {}

        /// The groups to ask about now.
        public mutating func groupsToAsk(_ groups: [SidebarItem], item: (UUID) -> SidebarItem?, cards: Bool, enabled: Bool,
                                         available: Bool) -> [UUID] {
            guard cards, enabled, available else { seen = nil; return [] }
            let first = seen == nil
            var seen = self.seen ?? []
            var ask: [UUID] = []
            for group in groups where (group.isLinkGroup || !seen.contains(group.id)) && GroupEmoji.takes(group, item: item, cards: cards) {
                let count = GroupAutoColor.sites(of: group, item: item).count
                guard count >= 2 else {
                    if group.isLinkGroup { seen.remove(group.id) }
                    continue
                }
                if (!first || group.isLinkGroup), GroupEmoji.asks(group, item: item, sites: count, cards: cards,
                                                                 enabled: enabled, available: available, askedBefore: seen.contains(group.id)) {
                    ask.append(group.id)
                }
                seen.insert(group.id)
            }
            self.seen = seen
            return ask
        }
    }

    /// A page's title on one line: control characters and line breaks become spaces, and runs of spaces one.
    static func line(_ title: String) -> String {
        let flat = String(String.UnicodeScalarView(title.unicodeScalars.map { scalar in
            scalar.properties.generalCategory == .control || CharacterSet.newlines.contains(scalar) ? " " : scalar
        }))
        return flat.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
