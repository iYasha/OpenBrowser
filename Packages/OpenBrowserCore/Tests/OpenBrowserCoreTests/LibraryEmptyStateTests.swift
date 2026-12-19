import Testing
@testable import OpenBrowserCore

/// Library pages emptied by a search or a filter (UI audit A4, Ivan, 19 Dec 2026): the title names the cause, a line
/// under it says what else narrows the list, and one button clears exactly what is on. Before, each said "No matches".
@Suite struct LibraryEmptyStateTests {
    let downloads = LibraryEmptyState.Noun("download", "downloads")
    let arcs = LibraryEmptyState(title: "Nothing here yet!", detail: "Come back after you’ve found some cool stuff to save.")

    /// A page that holds nothing says its own words (Arc's on Downloads), searched, filtered or not, with no button.
    @Test func anEmptyPageKeepsItsOwnWords() {
        for (q, f) in [("", [String]()), ("invoice", []), ("", ["Work"]), ("invoice", ["Work"])] {
            #expect(LibraryEmptyState.make(total: 0, query: q, filter: f, noun: downloads, empty: arcs) == arcs)
        }
        #expect(LibraryEmptyState.make(total: nil, query: "  ", filter: [], noun: downloads, empty: arcs) == arcs,
                "a search of spaces is no search")
    }

    /// The search alone found nothing: its words in the title, how many it looked through, Clear Search.
    @Test func aSearchNamesItself() {
        let s = LibraryEmptyState.make(total: 214, query: " invoice ", filter: [], noun: downloads, empty: arcs)
        #expect(s.title == "No results for “invoice”")
        #expect(s.detail == "None of the 214 downloads match.")
        #expect(s.clear == .search && s.clear?.title == "Clear Search")
        #expect(LibraryEmptyState.make(total: 1, query: "x", filter: [], noun: downloads, empty: arcs).detail == "Your only download doesn’t match.")
        let media = LibraryEmptyState.make(total: nil, query: "holiday", filter: [], noun: .init("file", "files"), empty: arcs)
        #expect(media.title == "No results for “holiday”" && media.detail == nil && media.clear == .search,
                "Media's scan applies the search, so it can't count what it passed over")
    }

    /// A filter left on with the search field empty: the title says the filter hides everything, the line names it.
    @Test func aFilterLeftOnSaysSo() {
        let s = LibraryEmptyState.make(total: 214, query: "", filter: ["PDF"], noun: downloads, empty: arcs)
        #expect(s.title == "Filter hides all 214 downloads")
        #expect(s.detail == "Nothing matches “PDF”.")
        #expect(s.clear == .filter && s.clear?.title == "Clear Filter")
        let two = LibraryEmptyState.make(total: 3, query: "", filter: ["Auto-Closed", "Little Window"],
                                         noun: .init("archived tab", "archived tabs"), empty: arcs)
        #expect(two.title == "Filter hides all 3 archived tabs" && two.detail == "Nothing matches “Auto-Closed” and “Little Window”.")
        #expect(LibraryEmptyState.make(total: 1, query: "", filter: ["Work"], noun: downloads, empty: arcs).title == "Filter hides your only download")
    }

    /// Both on: the search names itself, the line says the filter narrows the list too, and one button clears both.
    @Test func searchAndFilterClearTogether() {
        let s = LibraryEmptyState.make(total: 214, query: "invoice", filter: ["PDF"], noun: downloads, empty: arcs)
        #expect(s.title == "No results for “invoice”")
        #expect(s.detail == "The “PDF” filter is also on. Clear both to see all 214 downloads.")
        #expect(s.clear == .searchAndFilter && s.clear?.title == "Clear Search & Filter")
        #expect(s.clear?.clearsSearch == true && s.clear?.clearsFilter == true)
        let three = LibraryEmptyState.make(total: 9, query: "a", filter: ["A", "B", "C"], noun: downloads, empty: arcs)
        #expect(three.detail == "The “A”, “B” and “C” filters are also on. Clear both to see all 9 downloads.")
    }

    /// The button clears only what narrows the list now.
    @Test func theButtonClearsExactlyWhatIsOn() {
        #expect(LibraryEmptyState.Clear.search.clearsSearch && !LibraryEmptyState.Clear.search.clearsFilter)
        #expect(!LibraryEmptyState.Clear.filter.clearsSearch && LibraryEmptyState.Clear.filter.clearsFilter)
        #expect(LibraryEmptyState.make(total: 5, query: "", filter: [], noun: downloads, empty: arcs).clear == nil)
    }
}
