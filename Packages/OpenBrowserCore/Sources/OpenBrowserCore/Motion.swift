import Foundation

/// How OpenBrowser's motion calms down when System Settings ▸ Accessibility ▸ Display ▸ Reduce motion is on: one rule for
/// every animation, so a new one is calm by default instead of opt-in per file (UI audit F2). Before it, the hover fades
/// listened and the largest motions didn't: the space pager slid the whole column on every ⌃1–9, the loading bar swept
/// on every load, the toast popped, Peek zoomed, the floating sidebar overshot.
///
/// The rule is Apple's (Human Interface Guidelines, Motion): a slide or a zoom becomes a dissolve, and what repeats
/// stands still. With the switch off nothing changes: Arc's motion runs as measured. Arc ignores the switch (its pager
/// slides and its loading bar sweeps either way), so this departs from Arc only for someone who turned it on.
public enum Motion {
    /// What a motion does on screen.
    public enum Kind: CaseIterable, Sendable {
        /// Moves something across: the space pager's settle, the floating sidebar and a floating toolbar coming out, the
        /// player card's title riding its edge.
        case slide
        /// Grows or shrinks something: Peek's zoom, a menu opening from 95 %, an Easel tile growing under the pointer.
        case scale
        /// Springs past its rest and back: the toast's pop, Peek's expand bounce.
        case overshoot
        /// Turns a glyph: the sidebar's + into an ×.
        case turn
        /// Repeats for as long as something lasts: the loading bar's pulse and sweep.
        case loop
        /// Changes opacity only.
        case fade
    }

    /// The form a motion takes.
    public enum Calm: Equatable, Sendable {
        /// The motion as designed.
        case asDesigned
        /// No movement, size change or overshoot: it lands at once, the old look fading into the new over this many
        /// seconds.
        case fade(TimeInterval)
        /// One still frame, for as long as the motion would have repeated.
        case still

        /// The fade's length, nil when the motion isn't one.
        public var fadeDuration: TimeInterval? {
            if case .fade(let d) = self { return d }
            return nil
        }

        /// Whether position, size or angle animate.
        public var moves: Bool { self == .asDesigned }
    }

    /// A slide's cross-fade: long enough to read as one page replacing another.
    public static let crossFade: TimeInterval = 0.15
    /// A scale's, an overshoot's or a turn's fade: short enough not to hold up what comes next.
    public static let quickFade: TimeInterval = 0.12

    /// `kind` with Reduce motion on.
    public static func reduced(_ kind: Kind) -> Calm {
        switch kind {
        case .slide: return .fade(crossFade)
        case .scale, .overshoot, .turn: return .fade(quickFade)
        case .loop: return .still
        // A fade is already what Reduce motion asks for.
        case .fade: return .asDesigned
        }
    }

    /// `kind` with Reduce motion on or off.
    public static func calm(_ kind: Kind, reduceMotion: Bool) -> Calm { reduceMotion ? reduced(kind) : .asDesigned }
}
