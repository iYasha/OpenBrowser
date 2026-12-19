import Foundation
import Testing
@testable import OpenBrowserCore

/// An Easel is light in Light appearance and dark in Dark, as Arc's (GitHub #1042); OpenBrowser's stayed dark.
struct EaselTonesTests {
    private func rgb255(_ i: EaselTones.Ink) -> [Int] { [i.r, i.g, i.b].map { Int(($0 * 255).rounded()) } }

    @Test(Upstream.issue(1042))
    func lightIsArcsWhiteEasel() {
        let t = EaselTones(dark: false)
        #expect(rgb255(t.canvas) == [255, 255, 255] && t.canvas.alpha == 1, "a flat white canvas, no veiled backdrop")
        #expect(rgb255(t.ink) == [0, 0, 0], "black text (Arc's TextColor)")
        #expect(t.barColor == "#FFFFFF", "a light toolbar above it")
        #expect(rgb255(t.toolBar) == [255, 255, 255] && rgb255(t.toolGlyph) == [95, 88, 128], "Arc's FloatingElementBackground and ToolbarIcon")
        #expect(rgb255(t.toolHover) == [240, 241, 243] && rgb255(t.toolPicked) == [227, 230, 231])
    }

    @Test(Upstream.issue(1042))
    func darkKeepsTheEaselAsItWas() {
        let t = EaselTones(dark: true)
        #expect(rgb255(t.canvas) == [0, 0, 0] && t.canvas.alpha == 0.5, "the backdrop under a 50 % veil")
        #expect(t.barColor == "#1E1E1E" && rgb255(t.peekCanvas) == [11, 11, 11])
        #expect(rgb255(t.ink) == [255, 255, 255] && t.ink.alpha == 0.92)
        #expect(rgb255(t.toolBar) == [15, 13, 0] && t.toolPicked.alpha == 0.22 && t.toolHover.alpha == 0.145 && t.toolLine.alpha == 0.1)
    }

    /// Link and capture cards follow the Easel's appearance (UX audit K4): Arc's dark export look in Dark, as before;
    /// in Light a white card in a 12 % hairline, where every card was black on the white canvas.
    @Test func cardsFollowTheAppearance() {
        let dark = EaselTones(dark: true)
        #expect(rgb255(dark.cardFill) == [0, 0, 0] && rgb255(dark.cardBorder) == [104, 106, 107] && dark.cardFiller == dark.cardBorder)
        #expect(rgb255(dark.cardTitle) == [216, 216, 216] && rgb255(dark.cardChip) == [27, 27, 27] && dark.cardSecondary.alpha == 0.5)
        let light = EaselTones(dark: false)
        #expect(rgb255(light.cardFill) == [255, 255, 255] && light.cardFill.alpha == 1, "a white card, not black")
        #expect(rgb255(light.cardBorder) == [0, 0, 0] && light.cardBorder.alpha == 0.12, "a 12 % hairline")
        #expect(rgb255(light.cardFiller) == [228, 228, 231] && rgb255(light.cardTitle) == [28, 28, 30])
        #expect(rgb255(light.cardSecondary) == [0, 0, 0] && light.cardSecondary.alpha == 0.5)
        #expect(rgb255(light.cardChip) == [240, 240, 242])
    }
}
