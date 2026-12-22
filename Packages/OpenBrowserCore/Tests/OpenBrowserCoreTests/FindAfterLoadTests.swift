import OpenBrowserCore
import Foundation
import Testing

struct FindAfterLoadTests {
    let tab = UUID(), other = UUID()

    /// A link loaded another page in the tab with the find bar's words in it: the bar showed no matches until the words
    /// changed. The load that ended the search searches the new page once as it ends, and never again after.
    @Test func theLoadThatEndedTheSearchSearchesOnceAsItEnds() {
        var after = FindAfterLoad()
        after.loadStopped(tab)
        let first = after.loadEnded(tab)
        // A frame of the page (an ad, a widget) ends loading again and again: no search loop.
        let again = after.loadEnded(tab)
        after.loadStopped(tab)
        let next = after.loadEnded(tab)
        #expect(first && !again && next)
    }

    @Test func aLoadThatEndedNoSearchSearchesNothing() {
        var after = FindAfterLoad()
        let none = after.loadEnded(tab)
        after.loadStopped(tab)
        let elsewhere = after.loadEnded(other)
        let here = after.loadEnded(tab)
        #expect(!none && !elsewhere && here)
    }

    /// The person searched while the page loaded (typed, ⌘G): that search stands, and the load's end adds none.
    @Test func aSearchStartedMeanwhileStands() {
        var after = FindAfterLoad()
        after.loadStopped(tab)
        after.searched()
        let ended = after.loadEnded(tab)
        #expect(!ended)
    }

    @Test func onlyTheBarOverTheLoadedTabWithWordsInItSearchesAgain() {
        func again(barShown: Bool = true, barTab: UUID? = nil, shownTab: UUID? = nil, query: String = "cobalt",
                   findsWhileTyping: Bool = true) -> Bool {
            FindAfterLoad.searchesAgain(loaded: tab, barShown: barShown, barTab: barTab ?? tab, shownTab: shownTab ?? tab,
                                        query: query, findsWhileTyping: findsWhileTyping)
        }
        #expect(again())
        #expect(!again(barShown: false))
        #expect(!again(barTab: other))
        #expect(!again(shownTab: other))
        #expect(!again(query: ""))
        #expect(!again(query: "\r"))
        // In an Ask on Page conversation the field holds a question, and typing doesn't find.
        #expect(!again(findsWhileTyping: false))
    }

    /// Only another page ends the bar's search: a main-frame navigation since it searched. A frame's load is the same page.
    @Test func onlyAnotherPageEndsTheSearch() {
        #expect(!FindAfterLoad.loadEndsSearch(navigationNow: 3, searchedOn: 3), "a frame's load")
        #expect(FindAfterLoad.loadEndsSearch(navigationNow: 4, searchedOn: 3), "a link's page")
        #expect(FindAfterLoad.loadEndsSearch(navigationNow: 0, searchedOn: nil), "nothing known: as before, it ends")
    }

    /// Changing documents closes the bar. Reloads and same-document history do not.
    @Test(Upstream.issue(2149)) func anotherPageClosesTheBarAReloadDoesNot() {
        let page = "https://example.test/a?q=1"
        #expect(FindAfterLoad.closesBar(leaving: page, for: "https://example.test/b", newDocument: true), "a link to another page")
        #expect(FindAfterLoad.closesBar(leaving: page, for: "https://example.test/a?q=2", newDocument: true), "the same path with another query")
        #expect(FindAfterLoad.closesBar(leaving: page, for: "https://other.test/a?q=1", newDocument: true), "another site")
        #expect(!FindAfterLoad.closesBar(leaving: page, for: page, newDocument: true), "a reload")
        #expect(!FindAfterLoad.closesBar(leaving: page, for: page + "#section", newDocument: false))
        #expect(!FindAfterLoad.closesBar(leaving: page, for: "https://example.test/b", newDocument: false), "pushState")
        #expect(!FindAfterLoad.closesBar(leaving: page + "#top", for: page + "#end", newDocument: false), "another anchor on it")
        #expect(!FindAfterLoad.closesBar(leaving: page + "#top", for: page + "#top", newDocument: true), "a reload of a page at an anchor")
        #expect(!FindAfterLoad.closesBar(leaving: nil, for: page, newDocument: true), "no address yet: nothing to leave")
        #expect(!FindAfterLoad.closesBar(leaving: "", for: page, newDocument: true), "no address yet: nothing to leave")
    }
}
