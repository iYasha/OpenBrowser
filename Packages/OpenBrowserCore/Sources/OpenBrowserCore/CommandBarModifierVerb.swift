import Foundation

/// What a command bar row does with ⌘ or ⌥ held, and the words it shows for that while the key is down (UX audit K3).
/// ⌘Return opens the row's page in a background tab and keeps the bar open; ⌥Return opens it in Split View beside the
/// tab in front (CommandBarController.commitInBackground, commitInSplit). Nothing on screen said so: an open tab's row
/// carried "Switch to Tab" and every other row nothing. Held, the key swaps every row's trailing words for what Return
/// would do then; let go, the rows read as before. A footer under the rows names the three Returns. Not in Arc, whose
/// bar has the same keys and no hint of them; OpenBrowser's own, built from the bar's trailing words and key caps.
public enum CommandBarModifierVerb {
    /// The modifier held, as the bar reads it: ⌘ or ⌥ alone; anything else (none, ⇧, ⌃, both) is Return's own.
    public enum Held: String, Equatable, Sendable {
        case none, command, option
    }

    /// What Return does with a row, as far as the verbs go.
    public enum Row: Equatable, Sendable {
        /// An open tab. Return switches to it; ⌘Return opens its address again in a background tab (#85); ⌥Return puts it
        /// beside the tab in front, which only a tab of the same space can join (else ⌥Return switches, as Return does).
        case openTab(sameSpace: Bool)
        /// A page Return opens: a visited page, a top site, a typed address, an archived tab.
        case page
        /// A search Return runs: the typed text, a suggestion, a site's search.
        case search
        /// A command, a space, a folder: nothing to open in a tab, so ⌘ and ⌥ do what Return does.
        case other
    }

    /// What the bar's window can do: a Little Window opens nothing in the background, and Split View needs a page in
    /// front to split with (not the empty New Tab, not a Little Window).
    public struct Host: Equatable, Sendable {
        public var background: Bool
        public var split: Bool
        public init(background: Bool, split: Bool) { (self.background, self.split) = (background, split) }
        public static let none = Host(background: false, split: false)
    }

    /// ⌘ alone or ⌥ alone, from the key's flags; ⇧, ⌃ or both of them leave the rows as they are.
    public static func held(command: Bool, option: Bool, shift: Bool = false, control: Bool = false) -> Held {
        guard !shift, !control else { return .none }
        switch (command, option) {
        case (true, false): return .command
        case (false, true): return .option
        default: return .none
        }
    }

    /// The row's trailing words with `held` down, nil for its own (Return's, or what ⌘ or ⌥ falls back to).
    public static func verb(for row: Row, held: Held, host: Host) -> String? {
        switch (held, row) {
        case (.none, _), (_, .other): return nil
        case (.command, _) where !host.background, (.option, _) where !host.split: return nil
        case (.command, .openTab): return "Open Again in Background"
        case (.command, .page): return "Open in Background"
        case (.command, .search): return "Search in Background"
        case (.option, .openTab(let sameSpace)): return sameSpace ? "Open in Split View" : nil
        case (.option, .page): return "Open in Split View"
        case (.option, .search): return "Search in Split View"
        }
    }

    /// One of the footer's hints: the key caps, then what they do.
    public struct Hint: Equatable, Sendable {
        public var keys: [String]
        public var label: String
        /// The modifier whose key lights while it is held, nil for plain Return.
        public var held: Held
    }

    /// The footer: Return, then the variants the window can do.
    public static func hints(host: Host) -> [Hint] {
        var hints = [Hint(keys: ["↩"], label: "Open", held: .none)]
        if host.background { hints.append(Hint(keys: ["⌘", "↩"], label: "Background tab", held: .command)) }
        if host.split { hints.append(Hint(keys: ["⌥", "↩"], label: "Split View", held: .option)) }
        return hints
    }

    /// The footer shows under the ⌘T bar's rows when the window can do a variant; not in the sidebar's address panel, the
    /// developer bar's panel or the Little Window's card, which are Arc's own compact panels, and not without rows.
    public static func showsFooter(rows: Int, compact: Bool, host: Host) -> Bool {
        rows > 0 && !compact && (host.background || host.split)
    }

    /// The footer's height in points, and its type size.
    public static let footerHeight = 34.0
    public static let footerSize = 11.5
}
