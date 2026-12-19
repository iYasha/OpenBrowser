import CoreGraphics
import Testing
@testable import OpenBrowserCore

/// Settings ▸ Design ▸ Sidebar ▸ Tab size ▸ Corners reaches every sidebar shape, not only the rows, fills and tiles (UI
/// audit A1): the space's name, the header's, dock's and rows' buttons, the URL field's accessories, the player, the
/// drop strip and badge, the empty favorites card and the Library's field.
@Suite struct SidebarCornersTests {
    /// Arc's corners: measured on Arc 1.177 (docs/arc-reverse-engineering.md, "Sidebar corner curves") or, where Arc
    /// wasn't measured, as OpenBrowser drew them before the slider reached them.
    @Test func arcsCorners() {
        let arc: [SidebarCorners.Shape: CGFloat] = [.header: 12, .button: 6, .accessory: 9, .player: 6, .dropStrip: 10,
                                                    .dropBadge: 11, .emptyCard: 12, .libraryField: 12]
        #expect(Set(arc.keys) == Set(SidebarCorners.Shape.allCases))
        for (shape, r) in arc { #expect(SidebarCorners.arc(shape) == r, "\(shape)") }
    }

    /// Square at 0 %, Arc's at 100 %, twice Arc's at 200 %, read through the saved setting as the sidebar reads it; in
    /// whole points and never smaller at a rounder setting.
    @Test func everyShapeFollowsTheSlider() {
        func at(_ percent: Double, _ shape: SidebarCorners.Shape) -> CGFloat {
            var s = AppSettings()
            s.cornerRoundness = percent
            return s.tabSize.sidebarCorners.radius(shape)
        }
        for shape in SidebarCorners.Shape.allCases {
            #expect(at(0, shape) == 0, "\(shape) at 0 %")
            #expect(at(100, shape) == SidebarCorners.arc(shape), "\(shape) at 100 %")
            #expect(at(200, shape) == 2 * SidebarCorners.arc(shape), "\(shape) at 200 %")
            #expect(at(50, shape) == (SidebarCorners.arc(shape) / 2).rounded(), "\(shape) at 50 %")
            var last: CGFloat = -1
            for p in stride(from: 0.0, through: 200, by: 10) {
                let r = at(p, shape)
                #expect(r >= last && r == r.rounded(), "\(shape) at \(p) %")
                last = r
            }
        }
        #expect(AppSettings().tabSize.sidebarCorners == SidebarCorners(), "Arc's by default")
    }

    /// One hover square: the header's and dock's buttons, a row's ✕ and mute and the player's buttons share Arc's 6 pt
    /// (Arc 1.177 measured 6 on the Sidebar toggle, Library, plus, dock and a pane's close fill; the rows had 7).
    @Test func oneHoverSquare() {
        #expect(SidebarCorners().radius(.button) == 6)
    }

    /// A shape whose height is given never rounds past a capsule: the 22 pt drop badge stays one at every roundness.
    @Test func neverPastACapsule() {
        let round = SidebarCorners(roundness: CornerRoundness(percent: 200))
        #expect(round.radius(.dropBadge, side: 22) == 11)
        #expect(round.radius(.button, side: 28) == 12)
        #expect(round.radius(.header, side: 30) == 15)
        #expect(SidebarCorners(roundness: CornerRoundness(percent: 0)).radius(.dropBadge, side: 22) == 0)
    }
}
