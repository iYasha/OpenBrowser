import CoreGraphics
import Foundation

/// The one short scale OpenBrowser's own surfaces draw from (UI audit F1, Dec 2026): the app had 32 corner radii,
/// 39 type sizes and 23 animation durations, most a point or a few hundredths of a second from each other, so two
/// cards side by side rarely matched. A surface OpenBrowser designed itself (Reader, the home page, Settings' own
/// parts) takes its corners, text and timing from here; a value measured from Arc keeps its measurement and says so
/// (docs/arc-parity.md), and is not moved to the scale.
public enum DesignScale {
    /// Corner radii, smallest to largest: a 4 pt chip or favicon, 6 for a small tile, 8 for a control, 10 for a
    /// field, 12 for a card, 16 for a panel. Anything round at the ends is a pill: half its height.
    public enum Radius {
        public static let xs: CGFloat = 4
        public static let sm: CGFloat = 6
        public static let md: CGFloat = 8
        public static let lg: CGFloat = 10
        public static let xl: CGFloat = 12
        public static let xxl: CGFloat = 16
        public static let steps: [CGFloat] = [xs, sm, md, lg, xl, xxl]

        /// Round ends: half of `height`.
        public static func pill(height: CGFloat) -> CGFloat { height / 2 }
    }

    /// Type sizes, in points: nine steps from a badge's 10 to a greeting's 28. 13 is the body size of macOS.
    public enum Text {
        public static let badge: CGFloat = 10
        public static let caption: CGFloat = 11
        public static let footnote: CGFloat = 12
        public static let body: CGFloat = 13
        public static let callout: CGFloat = 14
        public static let headline: CGFloat = 15
        public static let title3: CGFloat = 18
        public static let title2: CGFloat = 22
        public static let title: CGFloat = 28
        public static let steps: [CGFloat] = [badge, caption, footnote, body, callout, headline, title3, title2, title]
    }

    /// How long things take: `fast` for hover and press feedback, `base` for a control or a card changing, `slow` for
    /// something arriving or leaving; one spring for things that move into place.
    public enum Motion {
        public static let fast: TimeInterval = 0.12
        public static let base: TimeInterval = 0.2
        public static let slow: TimeInterval = 0.35
        public static let steps: [TimeInterval] = [fast, base, slow]

        /// The spring: settles in about 0.35 s (`slow`) with a slight overshoot, as SwiftUI's
        /// `.spring(response:dampingFraction:)` or Core Animation's mass-1 stiffness and damping.
        public static let springResponse: Double = 0.35
        public static let springDamping: Double = 0.8
        /// Core Animation's terms for the same spring (mass 1): stiffness (2π / response)², damping 4π · fraction / response.
        public static var springStiffness: Double { pow(2 * .pi / springResponse, 2) }
        public static var springDampingCoefficient: Double { 4 * .pi * springDamping / springResponse }
    }

    /// The step of `steps` nearest `value` (the smaller one on a tie), for moving a surface's old value onto the scale.
    public static func nearest<T: BinaryFloatingPoint>(_ value: T, in steps: [T]) -> T {
        steps.min { abs($0 - value) < abs($1 - value) || (abs($0 - value) == abs($1 - value) && $0 < $1) } ?? value
    }

    /// Whether `value` is one of `steps` (to a hundredth).
    public static func isOnScale<T: BinaryFloatingPoint>(_ value: T, in steps: [T]) -> Bool {
        steps.contains { abs($0 - value) < 0.005 }
    }
}
