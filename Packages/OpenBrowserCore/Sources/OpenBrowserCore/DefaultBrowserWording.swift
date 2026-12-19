import Foundation

/// What every place that offers to make OpenBrowser the default browser says: the onboarding's row (Dia's), Settings'
/// Account banner (Arc's), General's row, the Home page's bar (Dia's) and the OpenBrowser menu's row (Arc's). Each place
/// is where Arc or Dia had it; the words were five different ones for one press, so they are Arc's menu row's
/// everywhere (Ivan, Dec 2026).
public enum DefaultBrowserWording {
    /// Every button, and the menu row: Arc's "Set as Default Browser".
    public static let action = "Set as Default Browser"
    /// The onboarding's checkbox: the same words in a checkbox's sentence case, beside "Open OpenBrowser at login".
    public static let checkbox = "Set as default browser"
    /// While macOS's own "change your default web browser" dialog is up. The button can't be pressed again meanwhile.
    public static let pending = "Confirm in the dialog…"
    /// Settings' Account banner: Arc's "Arc isn't your default browser."
    public static let notDefault = "OpenBrowser isn’t your default browser."

    /// A button's title now: the action, or what to do while macOS asks.
    public static func button(prompting: Bool) -> String { prompting ? pending : action }

    /// The line beside a button, where a place has one: who opens links from other apps now. `current` is that
    /// browser's name, when OpenBrowser isn't it.
    public static func detail(isDefault: Bool, current: String?) -> String {
        if isDefault { return "Links from other apps open in OpenBrowser." }
        let name = current?.trimmingCharacters(in: .whitespaces) ?? ""
        return "Links from other apps open in \(name.isEmpty ? "another browser" : name)."
    }
}
