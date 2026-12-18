import OpenBrowserCore
import Testing

/// The iPhone widgets carry OpenBrowser's mark (GitHub #1949): the Lock Screen ones showed a magnifying glass.
struct MobileWidgetLookTests {
    @Test(Upstream.issue(1949))
    func everyWidgetShowsOpenBrowsersMark() {
        for family in MobileWidgetLook.Family.allCases {
            guard case .mark = MobileWidgetLook.glyph(family) else { Issue.record("\(family) has no mark"); continue }
        }
    }

    /// The Lock Screen draws in one colour: the mark's outline there, its colours on the Home Screen.
    @Test(Upstream.issue(1949))
    func theLockScreenShowsTheMarksOutline() {
        #expect(MobileWidgetLook.glyph(.lockCircular) == .mark(outline: true))
        #expect(MobileWidgetLook.glyph(.lockRectangular) == .mark(outline: true))
        #expect(MobileWidgetLook.glyph(.small) == .mark(outline: false))
        #expect(MobileWidgetLook.label(.lockRectangular) == "Search")
        #expect(MobileWidgetLook.label(.lockCircular) == nil)
    }
}
