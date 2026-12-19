import CoreGraphics

/// How a key cap is drawn wherever a hint names a key (UI audit C4). It is one flat cap, a wash of the ink of whatever it
/// sits on with the key's name on it, in two sizes: `inline` inside a line or a button, and `large` beside a sentence.
/// Their corners are a quarter of their height. The third is `field`, the hint at the end of a search field ("Search
/// YouTube [Tab]"): ⌘T's bar, measured from Arc, and Home's search field share it.
///
/// Two caps stay out of this family on purpose. A tooltip's caps (ArcTooltipLabel, and Home's shortcut tip drawn like
/// them) are raised, as Arc's are. Essential Shortcuts' blue cap is Arc's too.
public struct KeyCapSpec: Equatable, Sendable {
    public let height: CGFloat
    public let radius: CGFloat
    public let textSize: CGFloat
    /// Room either side of the key's name.
    public let padding: CGFloat
    /// The face: the ink at this alpha.
    public let fill: CGFloat
    /// The key's name: the ink at this alpha.
    public let glyph: CGFloat

    /// Inside a line or a button: a dialog's ESC and ↩.
    public static let inline = KeyCapSpec(height: 20, radius: 5, textSize: 11, padding: 5, fill: 0.10, glyph: 0.85)
    /// On its own beside a sentence: a toast's ⌘S and the agent pill's ↩ ⌘.
    public static let large = KeyCapSpec(height: 26, radius: 6.5, textSize: 13, padding: 8, fill: 0.10, glyph: 0.85)
    /// After a search field's hint: ⌘T's bar as Arc draws it (23 pt, 6 pt corners, 4 pt around "Tab", a 4 % wash,
    /// the word at 67 %), and Home's search field, which had a raised 19 pt cap of its own.
    public static let field = KeyCapSpec(height: 23, radius: 6, textSize: 13, padding: 4, fill: 0.04, glyph: 0.67)

    /// The cap's width for a name `text` points wide: the name with its padding, and never narrower than tall.
    public func width(text: CGFloat) -> CGFloat {
        max(height, text.rounded(.up) + 2 * padding)
    }

    /// The name a cap shows for a key: ⇥ is spelled out, as Arc spells it.
    public static func title(_ key: String) -> String {
        key == "⇥" ? "Tab" : key
    }
}
