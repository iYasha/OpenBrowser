import Foundation

/// The strip OpenBrowser lays over a page an agent touched (UI audit D4): the header banner (an agent changed the headers
/// this tab sends, `browser_headers`) and the handoff banner (a Little window an agent handed over to the person). They
/// were two different strips: stock Aqua bezel buttons, the only ones over a page; a "Dismiss" whose tooltip said
/// "Collapse banner to slim strip"; "Abort" in red on the strip itself; a warning that read like a log line ("not
/// isolated for sensitive passwords (reason)"); and a handoff strip in one hard-coded dark brown on a light Mac too.
///
/// Now one component (PageBannerView) in plain words: a leading symbol, one line, borderless buttons with a hover wash,
/// and a trailing ✕ that hides it, in Light and Dark. Hidden, a banner leaves a 4 pt rim of its colour, so the state still
/// shows; a click on the rim brings it back. These are OpenBrowser's own surfaces, with no Arc counterpart.
public enum PageBanner {
    /// The strip's height, and the rim a hidden banner leaves.
    public static let height: Double = 32
    public static let rim: Double = 4
    /// The text: 12 pt medium; the buttons: 12 pt semibold, a 6 pt corner wash under the pointer.
    public static let textSize: Double = 12
    public static let buttonCorner: Double = 6
    /// The ✕'s name (its tooltip and what VoiceOver says): it hides the banner, it doesn't dismiss what it is about.
    public static let closeTitle = "Hide"

    /// What the header banner is about: rules in force, rules the person paused, or rules a page's own headers beat.
    public enum State: Equatable, Sendable {
        case active
        case paused
        case conflict
    }

    /// The handoff banner's line: what happened, then what to do about it.
    public static func handoffText(agent: String) -> String { "\(agent) used this page. Avoid entering passwords." }

    /// The handoff banner's one button.
    public static func handoffButton(agent: String) -> String { "Return to \(agent)" }

    /// The header banner's buttons, in order: pause (or resume), then stop. "Stop" is the macOS word for ending what
    /// something is doing ("Abort" before); it isn't red on the strip, where nothing is confirmed.
    public static func headerButtons(paused: Bool) -> [String] { [paused ? "Resume" : "Pause", "Stop"] }

    /// An sRGB colour with its alpha.
    public struct Tone: Equatable, Sendable {
        public let rgb: RGB
        public let alpha: Double
        public init(_ rgb: RGB, _ alpha: Double = 1) { (self.rgb, self.alpha) = (rgb, alpha) }
    }

    /// A banner's colours in one appearance.
    public struct Tones: Equatable, Sendable {
        /// The strip (`background.alpha` is what shows without Reduce transparency; with it, opaque).
        public let background: Tone
        /// The text, the symbol and the buttons' titles.
        public let ink: Tone
        /// The ✕.
        public let secondary: Tone
        /// Under a button or the ✕ the pointer is on.
        public let wash: Tone
        /// The line under the strip.
        public let hairline: Tone
        /// The rim a hidden banner leaves.
        public let rim: Tone
    }

    /// The banner's colours for `state` in Dark (`dark`) or Light. Amber for an agent's work, grey once paused, red only
    /// for a conflict, where the page's own headers won.
    public static func tones(_ state: State, dark: Bool) -> Tones {
        func hex(_ v: Int) -> RGB { RGB(Double(v >> 16 & 0xFF) / 255, Double(v >> 8 & 0xFF) / 255, Double(v & 0xFF) / 255) }
        let ink: RGB, background: RGB, hairline: RGB, rim: RGB
        switch (state, dark) {
        case (.active, false): (background, ink, hairline, rim) = (hex(0xFCF2DC), hex(0x4A3410), hex(0xE6C27A), hex(0xDB820D))
        case (.active, true): (background, ink, hairline, rim) = (hex(0x3A2C14), hex(0xF8EBD0), hex(0x734F1F), hex(0xF7B038))
        case (.paused, false): (background, ink, hairline, rim) = (hex(0xEDEDF0), hex(0x52545C), hex(0xC7C7CC), hex(0x80828C))
        case (.paused, true): (background, ink, hairline, rim) = (hex(0x2B2B2F), hex(0xC7C9D1), hex(0x525259), hex(0x8F9199))
        case (.conflict, false): (background, ink, hairline, rim) = (hex(0xFCE8E3), hex(0x7D1F12), hex(0xE6998A), hex(0xD12E1C))
        case (.conflict, true): (background, ink, hairline, rim) = (hex(0x471F17), hex(0xFFD4C7), hex(0x8F3B2B), hex(0xF55C45))
        }
        return Tones(background: Tone(background, dark ? 0.96 : 0.98), ink: Tone(ink), secondary: Tone(ink, 0.75),
                     wash: Tone(ink, dark ? 0.1 : 0.08), hairline: Tone(hairline, dark ? 0.9 : 0.95), rim: Tone(rim))
    }
}
