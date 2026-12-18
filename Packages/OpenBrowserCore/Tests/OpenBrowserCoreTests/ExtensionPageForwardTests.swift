import Foundation
import OpenBrowserCore
import Testing

/// A page an extension opens by itself stays out of sight when it belongs to another space's profile (#1792).
struct ExtensionPageForwardTests {
    let work = UUID(), hobbies = UUID(), tab = UUID()

    /// Browsec's sale page, from the profile of a space the window isn't on: it waits there. OpenBrowser switched to that space.
    @Test(Upstream.issue(1792))
    func anUnaskedPageForAnotherSpaceStaysBehind() {
        #expect(!ExtensionPagePlacement.comesForward(.create(inSpace: hobbies), focused: work, spaceOfTab: { _ in nil }, askedByOpenBrowser: false))
        #expect(!ExtensionPagePlacement.comesForward(.select(tab: tab), focused: work, spaceOfTab: { _ in self.hobbies }, askedByOpenBrowser: false))
    }

    /// From the space in front (a toolbar button, a page's own extension), it opens as in Chrome.
    @Test(Upstream.issue(1792))
    func anUnaskedPageForThisSpaceComesForward() {
        #expect(ExtensionPagePlacement.comesForward(.create(inSpace: work), focused: work, spaceOfTab: { _ in nil }, askedByOpenBrowser: false))
        #expect(ExtensionPagePlacement.comesForward(.select(tab: tab), focused: work, spaceOfTab: { _ in self.work }, askedByOpenBrowser: false))
    }

    /// What OpenBrowser opens itself (an options page from Settings ▸ Extensions) goes to its space, as before (#107).
    @Test(Upstream.issue(1792))
    func whatOpenBrowserOpensAlwaysComesForward() {
        #expect(ExtensionPagePlacement.comesForward(.create(inSpace: hobbies), focused: work, spaceOfTab: { _ in nil }, askedByOpenBrowser: true))
    }
}
