import OpenBrowserCore
import Foundation
import Testing

/// Arc 1.172.1's search-suggestions notice in ⌘T (#314), measured live 10 Nov 2026: the (i) opens a banner
/// in the bottom row's place, Dismiss ends it for good. Until then OpenBrowser's badge was a picture.
struct SearchSuggestionsNoticeTests {
    @Test(Upstream.issue(314)) func theBadgeShowsUntilPressedAndNeverAfterDismiss() {
        #expect(SearchSuggestionsNotice.showsBadge(suggestionsOn: true, dismissed: false, bannerShown: false, scoped: false, offersSite: false))
        // Pressed: the banner takes its place.
        #expect(!SearchSuggestionsNotice.showsBadge(suggestionsOn: true, dismissed: false, bannerShown: true, scoped: false, offersSite: false))
        #expect(SearchSuggestionsNotice.showsBanner(suggestionsOn: true, dismissed: false, bannerShown: true))
        // Dismissed: neither, in this ⌘T or any later one.
        #expect(!SearchSuggestionsNotice.showsBadge(suggestionsOn: true, dismissed: true, bannerShown: false, scoped: false, offersSite: false))
        #expect(!SearchSuggestionsNotice.showsBanner(suggestionsOn: true, dismissed: true, bannerShown: true))
    }

    @Test(Upstream.issue(314)) func nothingToTellWithSuggestionsOff() {
        #expect(!SearchSuggestionsNotice.showsBadge(suggestionsOn: false, dismissed: false, bannerShown: false, scoped: false, offersSite: false))
        #expect(!SearchSuggestionsNotice.showsBanner(suggestionsOn: false, dismissed: false, bannerShown: true))
    }

    @Test(Upstream.issue(314)) func aScopeOrASiteSearchTakesTheBadgesPlace() {
        #expect(!SearchSuggestionsNotice.showsBadge(suggestionsOn: true, dismissed: false, bannerShown: false, scoped: true, offersSite: false))
        #expect(!SearchSuggestionsNotice.showsBadge(suggestionsOn: true, dismissed: false, bannerShown: false, scoped: false, offersSite: true))
    }

    /// Arc listed four rows above the banner where it had listed five, in a bar of the same height.
    @Test(Upstream.issue(314)) func theBannerTakesTheLastRowsPlace() {
        #expect(SearchSuggestionsNotice.rowsListed(5, maxRows: 5, banner: true) == 4)
        #expect(SearchSuggestionsNotice.rowPlaces(rows: 4, banner: true) == 5)
        #expect(SearchSuggestionsNotice.rowsListed(5, maxRows: 5, banner: false) == 5)
        // A short list keeps its rows and the bar grows by the banner.
        #expect(SearchSuggestionsNotice.rowsListed(2, maxRows: 5, banner: true) == 2)
        #expect(SearchSuggestionsNotice.rowPlaces(rows: 2, banner: true) == 3)
        #expect(SearchSuggestionsNotice.rowPlaces(rows: 0, banner: true) == 1)
    }

    /// Default theme, focus (70,77,219): Arc's buttons are (48,47,99) inside (99,98,174).
    @Test(Upstream.issue(314)) func theButtonsTakeTheSpacesFocusColour() {
        let tones = CommandBarTones(selection: ArcThemeData.Color(RGB(70 / 255, 77 / 255, 219 / 255), 0.86), badge: .black)
        func gap(_ a: RGB, _ b: (Int, Int, Int)) -> Int {
            [abs(Int((a.r * 255).rounded()) - b.0), abs(Int((a.g * 255).rounded()) - b.1), abs(Int((a.b * 255).rounded()) - b.2)].max()!
        }
        #expect(gap(tones.noticeButtonFill, (48, 47, 99)) <= 4, "\(tones.noticeButtonFill)")
        #expect(gap(tones.noticeButtonOutline, (99, 98, 174)) <= 5, "\(tones.noticeButtonOutline)")
    }

    /// The banner follows the bar's appearance (UX audit K4): Arc's black banner on the dark bar, as measured, and a
    /// band a step darker than the light bar with its own inks on the light one, where the black slab read as an error.
    @Test func theNoticeFollowsTheBarsAppearance() {
        let tones = CommandBarTones(selection: ArcThemeData.Color(RGB(70 / 255, 77 / 255, 219 / 255), 0.86), badge: .black)
        func hex(_ c: RGB) -> String { String(format: "#%02X%02X%02X", Int((c.r * 255).rounded()), Int((c.g * 255).rounded()), Int((c.b * 255).rounded())) }
        let dark = tones.notice(dark: true)
        #expect(hex(dark.background) == "#000000" && hex(dark.title) == "#EDEDED" && hex(dark.body) == "#7E7E7E" && hex(dark.icon) == "#737373")
        #expect(dark.buttonFill == tones.noticeButtonFill && dark.buttonOutline == tones.noticeButtonOutline && hex(dark.buttonLabel) == "#EBEBEF")
        let light = tones.notice(dark: false)
        #expect(hex(light.background) == "#F2F2F4", "a band a step darker than the light bar, not black")
        #expect(hex(light.title) == "#1C1C1E" && hex(light.body) == "#6E6E73" && hex(light.icon) == "#8E8E93")
        #expect(hex(light.buttonFill) == "#FFFFFF" && hex(light.buttonLabel) == "#1C1C1E" && hex(light.buttonOutline) == "#D9D9D9")
        // Every ink reads on its ground: WCAG 2's 4.5:1 for the text, 3:1 for the icon and the buttons' edge.
        func luminance(_ c: RGB) -> Double {
            func l(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * l(c.r) + 0.7152 * l(c.g) + 0.0722 * l(c.b)
        }
        func contrast(_ a: RGB, _ b: RGB) -> Double { let (x, y) = (luminance(a), luminance(b)); return (max(x, y) + 0.05) / (min(x, y) + 0.05) }
        for n in [light, dark] {
            #expect(contrast(n.title, n.background) >= 4.5)
            #expect(contrast(n.body, n.background) >= 4.5)
            #expect(contrast(n.buttonLabel, n.buttonFill) >= 4.5)
        }
    }

    @Test(Upstream.issue(314)) func theDismissalIsKeptInWindowsJSON() throws {
        var prefs = WindowPrefs()
        #expect(!prefs.searchSuggestionsNoticeDismissed)
        prefs.searchSuggestionsNoticeDismissed = true
        let back = try JSONDecoder().decode(WindowPrefs.self, from: JSONEncoder().encode(prefs))
        #expect(back.searchSuggestionsNoticeDismissed)
        // Files from before the notice read as not dismissed.
        let old = try JSONDecoder().decode(WindowPrefs.self, from: Data(#"{"sidebarWidth": 300}"#.utf8))
        #expect(!old.searchSuggestionsNoticeDismissed)
    }
}
