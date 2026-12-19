import Foundation

/// The tab menu's one Move to ▸ (UI audit A2, Ivan, 19 Dec 2026). Arc's tab menu has Move to ▸ for the spaces. OpenBrowser
/// had put Move to Group ▸ (Move to Folder ▸ off cards, discussion #987) and Move to Container ▸ (#1535) beside it: three
/// near-synonyms in a row, the bare one not saying it meant a space, and the container one in every Default space with no
/// container made. One Move to ▸ now holds them as sections: the spaces and New Space…, then a tab's groups (its space's
/// folders off cards) and the row that makes one, then Open in Container ▸ once a container exists. A container doesn't
/// move a tab; it opens the page again in that container's cookies, hence its name. The tabs picked and a folder take the
/// same submenu with the sections that apply to them; with one section it is Arc's own: the spaces, ──, New Space….
public enum TabMoveMenu {
    public static let title = "Move to"
    public static let containerTitle = "Open in Container"

    public enum Section: String, CaseIterable, Sendable {
        case space, group, container
    }

    /// What the menu was opened on.
    public enum Moving: Sendable {
        /// One tab's row.
        case tab
        /// Several rows picked with ⌘/⇧-click (#356).
        case picks
        /// A folder, a group or a split: it moves to another space as a whole.
        case folder
    }

    /// The submenu's sections, in order. Groups only for one tab (the picks have their own New Group/Folder row);
    /// containers only for tabs in a space that offers them (Default, not incognito), and only once one is made.
    public static func sections(moving: Moving, containersMade: Int, offersContainers: Bool) -> [Section] {
        var out: [Section] = [.space]
        if moving == .tab { out.append(.group) }
        if moving != .folder, offersContainers, containersMade > 0 { out.append(.container) }
        return out
    }

    /// The header over a section when the submenu has more than one: Space, and Group on cards or Folder off them
    /// (`TabGroupEdits.containerName`). The container section is a submenu of its own and has none.
    public static func header(_ section: Section, in sections: [Section], cards: Bool) -> String? {
        guard sections.count > 1 else { return nil }
        switch section {
        case .space: return "Space"
        case .group: return TabGroupEdits.containerName(cards: cards)
        case .container: return nil
        }
    }

    /// Whether a section puts ── before its last row (New Space…, the new group's row): Arc's spaces menu does, and with
    /// one section the submenu is Arc's; between sections the headers and separators already part the rows.
    public static func separatesNewRow(in sections: [Section]) -> Bool { sections.count == 1 }

    /// The row that closes the group section: Dia's New Group with Tab on cards, New Folder off them
    /// (`TabGroupEdits.moveToNewRow`).
    public static func newGroupRow(cards: Bool) -> String {
        cards ? "New Group with Tab" : TabGroupEdits.moveToNewRow(cards: false)
    }
}
