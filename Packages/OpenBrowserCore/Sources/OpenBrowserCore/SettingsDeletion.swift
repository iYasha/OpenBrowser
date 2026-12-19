import Foundation

/// Settings' one-click deletes (Ivan, Dec 2026). A press that removes something does one of two things:
/// - what can be put back goes at once, and a toast offers Undo (an unpacked extension's folder goes to the Trash);
/// - what can't be put back asks first, in a dialog that names what goes, and the button that opens that dialog
///   ends in "…", as a macOS button does when it asks for more before it acts (a container's cookies and site data,
///   the shortcuts someone recorded).
/// Before, all three went at one click with nothing to bring them back.
public enum SettingsDeletion: String, CaseIterable, Sendable {
    /// Extensions ▸ OpenBrowser's copies ▸ Remove: the copy Add Unpacked Extension… made.
    case extensionCopy
    /// Tabs ▸ Containers ▸ Remove…: its tabs leave it, and its cookies and site data go at the next launch.
    case container
    /// Shortcuts ▸ Reset All Shortcuts…, at the foot of the list and in its ••• menu.
    case allShortcuts

    /// Whether what it removes can be put back.
    public var isReversible: Bool { self == .extensionCopy }

    /// Asks in a dialog first; otherwise it acts at once and offers Undo.
    public var asksFirst: Bool { !isReversible }

    /// The button in Settings that starts it.
    public var buttonTitle: String {
        let verb: String
        switch self {
        case .extensionCopy, .container: verb = "Remove"
        case .allShortcuts: verb = "Reset All Shortcuts"
        }
        return asksFirst ? verb + "…" : verb
    }

    /// The dialog's button that does it; nil for a delete that doesn't ask.
    public var confirmTitle: String? {
        switch self {
        case .extensionCopy: return nil
        case .container: return "Remove"
        case .allShortcuts: return "Reset"
        }
    }

    /// The toast's button that puts back what went.
    public static let undo = "Undo"

    /// The toast once an unpacked copy is removed: where its folder went. `inTrash` false: the Trash couldn't take it
    /// (a volume without one), so it was deleted and the toast offers no Undo.
    public static func extensionCopyRemoved(_ name: String, inTrash: Bool) -> String {
        inTrash ? "Moved “\(name)” to the Trash" : "Removed “\(name)”"
    }

    /// The toast once Undo brought the copy back.
    public static func extensionCopyRestored(_ name: String) -> String { "Put “\(name)” back" }

    /// `name` empty: its name field was emptied.
    public static func containerTitle(_ name: String) -> String {
        let name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Remove this container?" : "Remove the “\(name)” container?"
    }

    /// What removing a container does (SidebarStore.removeContainer): its `tabs` load in their space's profile again, and
    /// its folder, cookies and all, goes at the next launch.
    public static func containerMessage(tabs: Int) -> String {
        let data = "its cookies and site data are deleted the next time OpenBrowser opens. This can’t be undone."
        switch tabs {
        case 0: return "I" + data.dropFirst()
        case 1: return "Its tab goes back to its space’s profile, and " + data
        default: return "Its \(tabs) tabs go back to their space’s profile, and " + data
        }
    }

    public static func shortcutsTitle(custom: Int) -> String {
        custom == 1 ? "Reset 1 custom shortcut?" : "Reset \(custom) custom shortcuts?"
    }

    /// What Reset All Shortcuts takes back: the keys and who gets them while a page wants them too (KeyBindingOverrides).
    public static func shortcutsMessage(custom: Int) -> String {
        custom == 1
            ? "It goes back to OpenBrowser’s default, with who gets its keys when a page wants them too. This can’t be undone."
            : "They go back to OpenBrowser’s defaults, with who gets their keys when a page wants them too. This can’t be undone."
    }
}
