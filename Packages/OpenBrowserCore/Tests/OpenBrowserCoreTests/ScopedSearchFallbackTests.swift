import OpenBrowserCore
import Testing

/// A Tabs or Actions scope that matches nothing offers the next step instead of collapsing to a bare field (UX audit K1).
struct ScopedSearchFallbackTests {
    @Test func tabsWithNoMatchOfferTheWholeBarAndTheEngine() {
        #expect(ScopedSearchFallback.rows(scope: .tabs, query: "quarterly okr", listed: 0) == [.everywhere, .engine])
        #expect(ScopedSearchFallback.note(.tabs) == "No open tab matches.")
    }

    @Test func actionsWithNoMatchOfferTheWholeBarAndTheEngine() {
        #expect(ScopedSearchFallback.rows(scope: .actions, query: "zzz", listed: 0) == [.everywhere, .engine])
        #expect(ScopedSearchFallback.note(.actions) == "No action matches.")
    }

    @Test func aScopeThatListsSomethingKeepsItsRows() {
        for scope in [ScopedSearchFallback.Scope.tabs, .actions] {
            #expect(ScopedSearchFallback.rows(scope: scope, query: "git", listed: 1).isEmpty)
            #expect(ScopedSearchFallback.rows(scope: scope, query: "git", listed: 5).isEmpty)
        }
    }

    /// Nothing typed: the scope lists all it has; an empty one (no other tab open) stays empty, as there is nothing to search.
    @Test func nothingTypedOffersNothing() {
        for scope in [ScopedSearchFallback.Scope.tabs, .actions] {
            #expect(ScopedSearchFallback.rows(scope: scope, query: "", listed: 0).isEmpty)
            #expect(ScopedSearchFallback.rows(scope: scope, query: "   ", listed: 0).isEmpty)
        }
    }

    @Test func titlesQuoteWhatWasTyped() {
        #expect(ScopedSearchFallback.title(.everywhere, query: "quarterly okr", engine: "Google") == "Search everywhere for \u{201C}quarterly okr\u{201D}")
        #expect(ScopedSearchFallback.title(.engine, query: " quarterly okr ", engine: "DuckDuckGo") == "Search DuckDuckGo for \u{201C}quarterly okr\u{201D}")
    }
}
