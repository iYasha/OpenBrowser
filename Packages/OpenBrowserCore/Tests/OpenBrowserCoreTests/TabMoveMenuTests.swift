import Testing
@testable import OpenBrowserCore

/// The tab menu's one Move to ▸ (UI audit A2): the spaces, a tab's groups and Open in Container ▸ as sections of one
/// submenu, instead of Move to ▸, Move to Group ▸ (Move to Folder ▸) and Move to Container ▸ side by side.
@Suite struct TabMoveMenuTests {
    private typealias M = TabMoveMenu

    /// One tab: its space, then its groups, then Open in Container ▸ once a container is made in a space that offers
    /// them; the container row is gone while there is no container, and from a space on a profile or incognito.
    @Test func oneTabHasEverySection() {
        #expect(M.sections(moving: .tab, containersMade: 2, offersContainers: true) == [.space, .group, .container])
        #expect(M.sections(moving: .tab, containersMade: 0, offersContainers: true) == [.space, .group])
        #expect(M.sections(moving: .tab, containersMade: 3, offersContainers: false) == [.space, .group])
    }

    /// The tabs picked take the spaces and the containers (their own row makes a group); a folder, a group or a split
    /// moves to another space only.
    @Test func picksAndFoldersTakeWhatAppliesToThem() {
        #expect(M.sections(moving: .picks, containersMade: 1, offersContainers: true) == [.space, .container])
        #expect(M.sections(moving: .picks, containersMade: 0, offersContainers: true) == [.space])
        #expect(M.sections(moving: .folder, containersMade: 3, offersContainers: true) == [.space])
    }

    /// Headers name the sections only when there is more than one: Space, then Group on cards or Folder off them; a
    /// submenu of spaces alone is Arc's, with its ── before New Space….
    @Test func headersOnlyWithSeveralSections() {
        let all: [M.Section] = [.space, .group, .container]
        #expect(M.header(.space, in: all, cards: true) == "Space")
        #expect(M.header(.group, in: all, cards: true) == "Group")
        #expect(M.header(.group, in: all, cards: false) == "Folder")
        #expect(M.header(.container, in: all, cards: true) == nil)
        #expect(M.header(.space, in: [.space], cards: true) == nil)
        #expect(M.separatesNewRow(in: [.space]))
        #expect(!M.separatesNewRow(in: [.space, .group]))
    }

    /// The words: Arc's Move to, Open in Container (it opens the page again in other cookies, it doesn't move the tab),
    /// Dia's New Group with Tab on cards and New Folder off them.
    @Test func names() {
        #expect(M.title == "Move to")
        #expect(M.containerTitle == "Open in Container")
        #expect(M.newGroupRow(cards: true) == "New Group with Tab")
        #expect(M.newGroupRow(cards: false) == "New Folder")
    }
}
