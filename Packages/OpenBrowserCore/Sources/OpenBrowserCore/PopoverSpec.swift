import CoreGraphics
import Foundation

/// The popovers that drop from the toolbar (Translate, Notify Me, Reader's Aa) are one family (UI audit C3, Ivan,
/// Dec 2026). Each is the system's popover material with no fill of its own, as the Site Control Center's is (#942):
/// 236 pt wide with 12 pt in, a 30 pt round badge beside a 13 pt question, 32 pt buttons with 8 pt corners that answer
/// hover and press, and Return's button in the one accent. Before, the three were 236, ≈296 and 236 wide with 10 and
/// 16 pt insets, a 32 pt badge beside a 14 pt question, buttons with 4 and 5.5 pt corners, a tint over the material,
/// and stock segmented controls and bezel buttons in the Aa.
public enum PopoverSpec {
    public static let width: CGFloat = 236
    public static let inset: CGFloat = 12
    public static var contentWidth: CGFloat { width - 2 * inset }
    /// Between one row and the next.
    public static let rowGap: CGFloat = 10
    public static let badge: CGFloat = 30
    public static let badgeGap: CGFloat = 10
    /// The question and the field's text.
    public static let textSize: CGFloat = 13
    /// A section's name over its control (Reader's Font, Text size, Width, Page).
    public static let labelSize: CGFloat = 11
    public static let labelGap: CGFloat = 6
    public static let buttonHeight: CGFloat = 32
    public static let buttonRadius: CGFloat = 8
    public static let buttonGap: CGFloat = 8
    public static let buttonTextSize: CGFloat = 13
    public static let fieldHeight: CGFloat = 28
    public static let fieldRadius: CGFloat = 6
    /// A quiet button's fill, over the popover's ink.
    public static let quietFill: Double = 0.07
    /// Return's button: Arc's dialog blue (DialogPalette.accentFill), the same in Light and Dark.
    public static let accent = DialogPalette.dark.accentFill

    /// A button's fill: its own, 4 % more under the pointer, 8 % more pressed.
    public static func fill(_ base: Double, hovering: Bool, pressed: Bool) -> Double {
        base + (pressed ? 0.08 : hovering ? 0.04 : 0)
    }

    /// Two buttons side by side between the insets, `top` down from the popover's top.
    public static func pair(top: CGFloat) -> (leading: CGRect, trailing: CGRect) {
        let w = ((contentWidth - buttonGap) / 2).rounded(.down)
        return (CGRect(x: inset, y: top, width: w, height: buttonHeight),
                CGRect(x: width - inset - w, y: top, width: w, height: buttonHeight))
    }

    /// The question's room beside the badge.
    public static var textWidthBesideBadge: CGFloat { contentWidth - badge - badgeGap }

    /// The badge at the leading inset and the question beside it, each centred on the other; `textHeight` is the
    /// question's, wrapped in `textWidthBesideBadge`. The row is the taller of the two.
    public static func badgeRow(top: CGFloat, textHeight: CGFloat) -> (badge: CGRect, text: CGRect, height: CGFloat) {
        let height = max(badge, textHeight), mid = top + height / 2
        return (CGRect(x: inset, y: mid - badge / 2, width: badge, height: badge),
                CGRect(x: inset + badge + badgeGap, y: mid - textHeight / 2, width: textWidthBesideBadge, height: textHeight),
                height)
    }

    /// Reader's segmented choices: a track the content's width and 32 pt tall with 8 pt corners, its cells equal and
    /// edge to edge 3 pt in (the chosen one raised, 6 pt corners).
    public static let segmentHeight: CGFloat = 32
    public static let segmentRadius: CGFloat = 8
    public static let segmentPadding: CGFloat = 3
    /// The chosen cell's corners: the track's, a point rounder than its inset leaves (6 pt).
    public static var knobRadius: CGFloat { segmentRadius - segmentPadding + 1 }

    /// The cells of a track of `count` choices, in the track's own coordinates.
    public static func segments(_ count: Int) -> [CGRect] {
        guard count > 0 else { return [] }
        let inner = contentWidth - 2 * segmentPadding
        return (0..<count).map { i in
            let x0 = (segmentPadding + inner * CGFloat(i) / CGFloat(count)).rounded()
            let x1 = (segmentPadding + inner * CGFloat(i + 1) / CGFloat(count)).rounded()
            return CGRect(x: x0, y: segmentPadding, width: x1 - x0, height: segmentHeight - 2 * segmentPadding)
        }
    }

    /// Reader's page themes as swatches: 22 pt dots 10 apart, the chosen one ringed 2 pt out by a 2 pt accent line.
    public static let swatch: CGFloat = 22
    public static let swatchGap: CGFloat = 10
    public static let ringGap: CGFloat = 2
    public static let ringWidth: CGFloat = 2
    public static var swatchRowHeight: CGFloat { swatch + 2 * (ringGap + ringWidth) }
    /// The chosen swatch's ring: round, its gap and width out from the swatch.
    public static var ringRadius: CGFloat { swatch / 2 + ringGap + ringWidth }

    /// The dots of a row of `count` swatches, in the row's own coordinates: the first at the content's leading edge,
    /// room above and below for the ring, which reaches past the row's leading edge into the inset.
    public static func swatches(_ count: Int) -> [CGRect] {
        let edge = ringGap + ringWidth
        return (0..<count).map { CGRect(x: CGFloat($0) * (swatch + swatchGap), y: edge, width: swatch, height: swatch) }
    }

    /// The ring's outer edge around a chosen dot.
    public static func ring(around dot: CGRect) -> CGRect {
        dot.insetBy(dx: -(ringGap + ringWidth), dy: -(ringGap + ringWidth))
    }
}

/// Notify Me's words, one question instead of a title, the page's name, a long placeholder and a hint (UI audit C3).
public enum NotifyMePopoverCopy {
    public static let question = "Tell me when this page changes"
    /// The field's placeholder: left empty, any change counts.
    public static let placeholder = "Any change"
    public static func frequency(_ interval: PageWatchInterval) -> String { interval.title }
    public static func confirm(watching: Bool) -> String { watching ? "Done" : "Notify Me" }
}

/// A card over the page: the find bar and Ask on Page's card, and 5-Second Previews' card (UI audit C3). 12 pt
/// corners, a 1 pt hairline in the ink at 10 %, one shadow; the find bar and Ask's card on the popover material.
public enum OverPageCard {
    public static let radius: CGFloat = 12
    public static let hairline: CGFloat = 1
    public static let hairlineAlpha: Double = 0.1
}
