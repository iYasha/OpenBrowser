import CoreGraphics

/// What a Little Window's strip gives up as the window narrows, so the address stays readable down to 480 pt (Ivan,
/// 24 Dec 2026; Arc's pill shrinks to nothing there). It goes by the strip's widths and never by the page, so nothing
/// in the strip moves from one page to the next.
public enum LittleStripRoom {
    public struct Plan: Equatable, Sendable {
        /// "Open in <Space> ⌘O" reads "Open".
        public var shortOpen: Bool
        /// ↻ shows; ⌘R reloads either way.
        public var refresh: Bool

        public init(shortOpen: Bool, refresh: Bool) {
            (self.shortOpen, self.refresh) = (shortOpen, refresh)
        }
    }

    /// The link glyph, a domain of 15 letters and the start of the title.
    static let address: CGFloat = 210

    /// `pillRight`, `shortPillRight`: where the pill ends beside the whole button and beside "Open". `taken`: what the
    /// pill holds besides the address, the profile indicator and the puzzle piece.
    public static func plan(pillRight: CGFloat, shortPillRight: CGFloat, taken: CGFloat) -> Plan {
        func fits(_ right: CGFloat) -> Bool { right - LittleNavButtons.pillLeft(refresh: true) - taken >= address }
        return Plan(shortOpen: !fits(pillRight), refresh: fits(pillRight) || fits(shortPillRight))
    }
}
