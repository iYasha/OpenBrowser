import OpenBrowserCore
import Testing

/// Home's search bar shows Return's key cap where its Go button was (UI audit X1).
@Suite struct HomeReturnHintTests {
    @Test func nothingTypedShowsNoCap() {
        #expect(HomeReturnHint(query: "", selectedIndex: 0, searchHost: nil) == .init(shown: false, site: nil))
        #expect(HomeReturnHint(query: "   ", selectedIndex: 0, searchHost: "www.google.com") == .init(shown: false, site: nil))
    }

    @Test func somethingToOpenShowsTheCapAlone() {
        #expect(HomeReturnHint(query: "al", selectedIndex: 0, searchHost: nil) == .init(shown: true, site: nil))
        // A row picked with the arrows opens too, even with the field empty.
        #expect(HomeReturnHint(query: "", selectedIndex: 2, searchHost: nil) == .init(shown: true, site: nil))
    }

    @Test func aSearchRowNamesItsSiteBeforeTheCap() {
        #expect(HomeReturnHint(query: "cats", selectedIndex: 1, searchHost: "www.google.com") == .init(shown: true, site: "Google"))
        #expect(HomeReturnHint(query: "cats", selectedIndex: 1, searchHost: "duckduckgo.com").site == "Duckduckgo")
    }
}
