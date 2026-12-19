import Foundation

/// The command bar scoped to the space's open tabs or to the actions (Tab on "%" or on the empty field) when nothing
/// there matches what is typed. Until now the list emptied and the bar shrank to its field, with nothing to say why or
/// where to go next; the text had to be deleted, the scope left and the text typed again. Two rows take the list's
/// place instead: "Search everywhere for “…”", which leaves the scope and keeps the text (the plain bar's rows for it),
/// and "Search <engine> for “…”", and one quiet line under them says the scope found nothing. Not in Arc, whose scoped
/// list stays empty; OpenBrowser's own (UX audit K1).
public enum ScopedSearchFallback {
    /// The scopes that list rows of their own; a site's scope always has its one row, the text searched there.
    public enum Scope: Equatable, Sendable {
        case tabs, actions
    }

    public enum Row: Equatable, Sendable {
        /// Leaves the scope and keeps the text: the plain bar's rows for it. Return's row.
        case everywhere
        /// The text searched with the bar's engine.
        case engine
    }

    /// The rows the scope shows for `query` when it lists `listed` rows of its own: none while it lists any, or while
    /// nothing is typed (the empty scope lists every tab and every action).
    public static func rows(scope: Scope, query: String, listed: Int) -> [Row] {
        guard listed == 0, !query.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return [.everywhere, .engine]
    }

    /// "Search everywhere for “q”", "Search Google for “q”".
    public static func title(_ row: Row, query: String, engine: String) -> String {
        let q = "\u{201C}\(query.trimmingCharacters(in: .whitespaces))\u{201D}"
        switch row {
        case .everywhere: return "Search everywhere for \(q)"
        case .engine: return "Search \(engine) for \(q)"
        }
    }

    /// The line under the rows.
    public static func note(_ scope: Scope) -> String {
        switch scope {
        case .tabs: return "No open tab matches."
        case .actions: return "No action matches."
        }
    }

    /// The line's type size.
    public static let noteSize = 11.5
    /// Points the line adds under the rows: the line and the room round it.
    public static let noteHeight = 22.0

    /// The rows' ids in the bar's list, so Return on the first one leaves the scope instead of running a row.
    public static let everywhereID = "scopeEverywhere"
    public static let engineID = "scopeEngine"
}
