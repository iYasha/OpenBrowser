import CoreGraphics
import Testing
@testable import OpenBrowserCore

/// What a narrow Little Window's strip gives up so its address stays readable. The widths are the app's: the pill ends
/// 10 pt before "Open in <Space>", which ends 7 pt before the window's edge.
struct LittleStripRoomTests {
    private func plan(window: CGFloat, open: CGFloat = 191, short: CGFloat = 83, taken: CGFloat = 0) -> LittleStripRoom.Plan {
        LittleStripRoom.plan(pillRight: window - 7 - open - 10, shortPillRight: window - 7 - short - 10, taken: taken)
    }

    @Test func aWideWindowShowsEverything() {
        #expect(plan(window: 900) == .init(shortOpen: false, refresh: true))
    }

    /// The button's words go first: its tip and the ⌄ still say where the page opens.
    @Test func theOpenButtonShortensFirst() {
        #expect(plan(window: 590) == .init(shortOpen: true, refresh: true))
    }

    /// 480 pt is the narrowest a Little Window gets.
    @Test func theNarrowestWindowGoesWithoutRefresh() {
        #expect(plan(window: 480) == .init(shortOpen: true, refresh: false))
    }

    /// 210 pt: the link glyph, a domain of 15 letters and the start of the title. x 173 is the pill's start with ↻.
    @Test func theAddressKeepsItsRoom() {
        #expect(plan(window: 173 + 210 + 10 + 191 + 7) == .init(shortOpen: false, refresh: true))
        #expect(plan(window: 173 + 209 + 10 + 191 + 7) == .init(shortOpen: true, refresh: true))
        #expect(plan(window: 173 + 210 + 10 + 83 + 7) == .init(shortOpen: true, refresh: true))
        #expect(plan(window: 173 + 209 + 10 + 83 + 7) == .init(shortOpen: true, refresh: false))
    }

    /// The profile indicator and the puzzle piece take the address's room.
    @Test func whatThePillHoldsBesidesTheAddressCounts() {
        #expect(plan(window: 600, taken: 0) == .init(shortOpen: false, refresh: true))
        #expect(plan(window: 600, taken: 31) == .init(shortOpen: true, refresh: true))
        #expect(plan(window: 600, taken: 31 + 90) == .init(shortOpen: true, refresh: false))
    }
}
