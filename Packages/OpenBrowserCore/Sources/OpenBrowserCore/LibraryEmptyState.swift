import Foundation

/// What a Library page says while it lists nothing (UI audit A4, Ivan, 19 Dec 2026; not in Arc, whose pages said only their
/// own words). With nothing on the page at all it says the page's own words (Arc's "Nothing here yet!" on Downloads).
/// Emptied by a search or a filter, the title names the cause, a line under it says what else narrows the list, and one
/// button clears exactly what is on. Before, every such page said "No matches" and nothing else, so a filter left on from
/// yesterday with the search field empty looked like lost downloads.
public struct LibraryEmptyState: Equatable, Sendable {
    /// What the button clears: only what narrows the list now.
    public enum Clear: Equatable, Sendable {
        case search, filter, searchAndFilter

        public var title: String {
            switch self {
            case .search: "Clear Search"
            case .filter: "Clear Filter"
            case .searchAndFilter: "Clear Search & Filter"
            }
        }
        public var clearsSearch: Bool { self != .filter }
        public var clearsFilter: Bool { self != .search }
    }

    /// What a page lists, one and several: "download", "downloads".
    public struct Noun: Equatable, Sendable {
        public let one: String
        public let many: String
        public init(_ one: String, _ many: String) {
            self.one = one
            self.many = many
        }
    }

    public let title: String
    public let detail: String?
    public let clear: Clear?

    public init(title: String, detail: String?, clear: Clear? = nil) {
        self.title = title
        self.detail = detail
        self.clear = clear
    }

    /// The page with nothing in its list. `total` is how many it holds with no search and no filter, nil when the page
    /// can't tell (Media's scan applies the search itself); `filter` the picked filter chips' names; `empty` the page's
    /// own words for holding nothing, which stand whenever it holds nothing, searched or not.
    public static func make(total: Int?, query: String, filter: [String], noun: Noun, empty: LibraryEmptyState) -> LibraryEmptyState {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if total == 0 || (search.isEmpty && filter.isEmpty) { return empty }
        let all = total.map { $0 == 1 ? "your only \(noun.one)" : "all \($0) \(noun.many)" }
        let named = quotedList(filter)
        switch (search.isEmpty, filter.isEmpty) {
        case (false, true):
            let none = total.map { $0 == 1 ? "Your only \(noun.one) doesn’t match." : "None of the \($0) \(noun.many) match." }
            return LibraryEmptyState(title: "No results for “\(search)”", detail: none, clear: .search)
        case (true, false):
            return LibraryEmptyState(title: "Filter hides \(all ?? "everything")", detail: "Nothing matches \(named).", clear: .filter)
        default:
            let also = "The \(named) filter\(filter.count == 1 ? " is" : "s are") also on."
            return LibraryEmptyState(title: "No results for “\(search)”",
                                     detail: also + (all.map { " Clear both to see \($0)." } ?? ""), clear: .searchAndFilter)
        }
    }

    /// “A”, “A” and “B”, “A”, “B” and “C”.
    static func quotedList(_ names: [String]) -> String {
        let q = names.map { "“\($0)”" }
        guard let last = q.last else { return "" }
        return q.count == 1 ? last : q.dropLast().joined(separator: ", ") + " and " + last
    }
}
