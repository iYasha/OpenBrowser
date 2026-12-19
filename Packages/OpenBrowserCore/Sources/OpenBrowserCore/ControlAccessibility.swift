import Foundation

/// What VoiceOver and the keyboard get from the controls OpenBrowser draws itself (glyph buttons, the Little Window's
/// pill, popovers): a name for each, Return and Esc in a popover, the switcher saying where it is. The app's
/// AccessibleControlView gives a drawn control the role, the name and the press.
public enum ControlAccessibility {
    /// "Copy URL (⇧⌘C)" → ("Copy URL", ["⇧", "⌘", "C"]): a tooltip's text and its shortcut's keycaps, when it ends in
    /// one (ArcTooltipLabel draws them as keycaps).
    public static func splitShortcut(_ help: String) -> (text: String, caps: [String]) {
        guard help.hasSuffix(")"), let open = help.range(of: " (", options: .backwards) else { return (help, []) }
        let shortcut = String(help[open.upperBound..<help.index(before: help.endIndex)])
        let modifiers: Set<Character> = ["⌃", "⌥", "⇧", "⌘"]
        guard let first = shortcut.first, modifiers.contains(first), shortcut.count <= 6 else { return (help, []) }
        var caps = shortcut.prefix { modifiers.contains($0) }.map(String.init)
        let key = shortcut.drop { modifiers.contains($0) }
        if !key.isEmpty { caps.append(String(key)) }
        return (String(help[..<open.lowerBound]), caps)
    }

    /// What a control is called: its tooltip without the shortcut.
    public static func name(help: String) -> String { splitShortcut(help).text }

    /// What a key does in a popover.
    public enum PopoverKey: Equatable, Sendable {
        /// Presses the popover's primary button (the raised one).
        case primary
        /// Closes it.
        case cancel
    }

    /// Return or the keypad's Enter (36, 76) with no ⌘, ⌥ or ⌃ presses the primary button, as in a sheet; Esc (53) or
    /// ⌘. (47) closes. Only Notify Me's popover had them: Translate's could be tabbed to but not answered.
    public static func popoverKey(keyCode: UInt16, modifiers: KeyChord.Modifiers) -> PopoverKey? {
        let held = modifiers.intersection([.command, .option, .control])
        switch keyCode {
        case 36, 76: return held.isEmpty ? .primary : nil
        case 53: return held.isEmpty ? .cancel : nil
        case 47: return held == .command ? .cancel : nil
        default: return nil
        }
    }

    /// What the ⌃Tab switcher has VoiceOver say as it moves.
    /// "GitHub, 2 of 5": the card's title (Untitled without one) and its place, `index` from 0. It said nothing.
    public static func switcherAnnouncement(title: String, index: Int, count: Int) -> String {
        "\(title.isEmpty ? "Untitled" : title), \(index + 1) of \(count)"
    }

    /// Ask on Page's button, called what it reads; it was "Submit".
    public static let askButtonName = "Ask"

    /// An address field (the toolbar's, the sidebar's, the Little Window's pill): a button that edits the address.
    public static func addressName(_ address: String, notSecure: Bool = false) -> String {
        guard !address.isEmpty else { return "Address" }
        return "Address, \(address)" + (notSecure ? ", Not Secure" : "")
    }

    /// The Little Window's Copy Link, its puzzle piece, its "Open in <Space>" and the chevron beside it, which has the
    /// page open in another space. They have no tips (Little Arc's have none).
    public static let littleCopyLinkName = "Copy Link"
    public static let littleExtensionsName = "Extensions"
    public static func littleOpenName(space: String) -> String { "Open in \(space)" }
    public static let littleMoveName = "Open in Another Space"
    /// The profile indicator, which opens the profile menu.
    public static func littleProfileName(_ profile: String) -> String { "Profile, \(profile)" }

    /// The space header's •••, which opens the space's menu; it had no tip and no name.
    public static let spaceMenuName = "Space Options"

    /// The sidebar dock's +, which opens the menu that makes a space, a folder, a tab.
    /// It had no tip and no name (Arc's has no tip either).
    public static let dockPlusName = "New…"
}

extension SidebarRowAccessibility {
    /// The custom actions a tab's row offers: what its ✕ or − does (`close`, nil while it has none), then Mute or
    /// Unmute while it plays or is muted.
    /// Its buttons show only under the pointer, so VoiceOver had no way to close or mute a tab from its row. The close
    /// is named as its button's tip is (SidebarClose), without the shortcut.
    public static func tabActions(close: SidebarClose.Button?, muted: Bool, audible: Bool) -> [String] {
        var actions: [String] = []
        if let close { actions.append(ControlAccessibility.name(help: close.help)) }
        if muted { actions.append("Unmute Tab") } else if audible { actions.append("Mute Tab") }
        return actions
    }
}

extension SidebarTones {
    /// A sidebar glyph outside a row (SidebarGlyphButton: Create Folder, +, a card's buttons). On a light space, black
    /// 0.59 while the window is in front, the tone Arc's header glyphs take then (5.5:1 on white), and Arc's 0.26 only
    /// behind: OpenBrowser drew them at 0.26 always, 1.9:1, beside header glyphs at 0.59. Increase Contrast takes either
    /// appearance to 0.75. Dark spaces keep Arc's white 0.55.
    public static func glyph(dark: Bool, active: Bool, increaseContrast: Bool) -> Tone {
        if increaseContrast { return Tone(white: dark, alpha: 0.75) }
        return dark ? Tone(white: true, alpha: 0.55) : Tone(white: false, alpha: active ? 0.59 : 0.26)
    }
}
