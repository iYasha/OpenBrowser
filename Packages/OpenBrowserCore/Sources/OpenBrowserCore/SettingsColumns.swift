import Foundation

/// Where Settings' content sits (UI/UX audit S4, Ivan, Dec 2026). Arc's Settings window is 684 pt wide with its cards
/// 556 pt wide, 64 pt in (Arc 1.172.2, GitHub #372). OpenBrowser's window is wider by the list down its left (Pacct's
/// mockups, 11 Dec 2026), and only the tabs with pages had that list: the six without stretched their cards to 736 pt at
/// x 64, so a click along the tabs moved the content sideways and back. Every tab after the first has the list now and
/// the page beside it is Arc's width. The first tab (the member card, sync and your data) keeps the whole window: its
/// rows were laid out beside the card at that width, and four of them ran to two lines in Arc's page. Search's results
/// take the whole width too.
public enum SettingsColumns {
    /// The list down the left: a tab's pages, or the sections of its one page.
    public static let listWidth: Double = 179
    /// Arc's window width, the page beside the list.
    public static let pageWidth: Double = 684
    /// Arc's margin each side of the cards.
    public static let inset: Double = 64
    /// The first tab sits 34 pt in, as Arc's Account tab: the member card and the cards beside it.
    public static let accountInset: Double = 34
    /// The list, its 1 pt hairline and the page.
    public static let windowWidth: Double = listWidth + 1 + pageWidth

    /// What the window shows under its tabs: the list's width (nil while searching) and where the content sits.
    public struct Layout: Equatable, Sendable {
        public let listWidth: Double?
        public let contentX: Double
        public let contentWidth: Double
    }

    /// The same for every tab after the first, so a click along them moves nothing sideways: the list, then Arc's page
    /// with its cards 556 pt wide at x 244. The first tab and search's results take the whole window.
    public static func layout(for tab: SettingsTab, searching: Bool = false) -> Layout {
        if searching { return Layout(listWidth: nil, contentX: inset, contentWidth: windowWidth - 2 * inset) }
        if tab == .sync { return Layout(listWidth: nil, contentX: accountInset, contentWidth: windowWidth - 2 * accountInset) }
        return Layout(listWidth: listWidth, contentX: listWidth + 1 + inset, contentWidth: pageWidth - 2 * inset)
    }

    /// The side of the big keys over a shortcut's name: Arc's 64 pt, smaller when `count` of them, `spacing` apart,
    /// would not fit the detail column beside Arc's 340 pt list (`width`, 200 pt in Arc's page).
    public static func keyCapSide(count: Int, width: Double, spacing: Double = 6, largest: Double = 64) -> Double {
        let n = Double(max(count, 1))
        return min(largest, ((width - spacing * (n - 1)) / n).rounded(.down))
    }
}

/// One row of the list down the left of Settings.
public enum SettingsListRow: Hashable, Sendable, Identifiable {
    /// A page of a tab that has pages.
    case page(SettingsPage)
    /// A section of a tab's one page, by its header: a click scrolls the page to it.
    case section(String)
    /// The top of a tab's one page: what comes before its first header, or the whole tab when it has no sections.
    case top(SettingsTab)

    public var id: String {
        switch self {
        case .page(let p): return "page:" + p.rawValue
        case .section(let s): return "section:" + s
        case .top(let t): return "top:" + t.rawValue
        }
    }

    /// The row's name. The first tab's is "Account", never the name on its tab (the Mac user's).
    public var title: String {
        switch self {
        case .page(let p): return p.title
        case .section(let s): return s
        case .top(let t): return t == .sync ? "Account" : t.title(fullName: "")
        }
    }
}

/// A section header of the page shown, and where it is: its top, 0 the top of what shows.
public struct SettingsHeaderMark: Equatable, Sendable {
    public let title: String
    public let y: Double
    public init(title: String, y: Double) {
        self.title = title
        self.y = y
    }
}

/// The list down the left of a tab with one page (UI/UX audit S4): its sections, so a long page like General or
/// Privacy can be jumped through, and the row of the section being read.
public enum SettingsSections {
    /// The tabs whose page starts with something before its first header (the member card, the profiles list,
    /// the shortcuts list): their list starts with the tab itself, for the top of the page.
    static func opensBeforeItsFirstHeader(_ tab: SettingsTab) -> Bool {
        switch tab {
        case .sync, .profiles, .shortcuts: return true
        default: return false
        }
    }

    /// A tab's pages; for a tab of one page, its headers in order (each once), after a row for the top when the page
    /// starts before its first header. A page with fewer than two places to go lists the tab alone.
    public static func rows(for tab: SettingsTab, headers: [String]) -> [SettingsListRow] {
        if !tab.pages.isEmpty { return tab.pages.map { .page($0) } }
        var seen = Set<String>()
        let sections = headers.filter { !$0.isEmpty && seen.insert($0).inserted }.map { SettingsListRow.section($0) }
        let rows = (opensBeforeItsFirstHeader(tab) ? [.top(tab)] : []) + sections
        return rows.count < 2 ? [.top(tab)] : rows
    }

    /// The row of the section being read, of `rows`: the last whose header has passed a line a third of the way down
    /// what shows (`height` tall), or the one clicked last (`picked`) while its header shows and none after it has
    /// passed that line, so a click on a short last section, which can't scroll to the top, still lights it.
    /// Before any header has passed, and while the page is scrolled to its top (`atTop`: the Account tab's first header
    /// sits beside the member card, past that line), the first row. Nil for a tab with pages: its page is lit instead.
    public static func current(of rows: [SettingsListRow], marks: [SettingsHeaderMark], height: Double,
                               picked: SettingsListRow? = nil, atTop: Bool = false) -> SettingsListRow? {
        let order = rows.filter { if case .page = $0 { return false } else { return true } }
        guard let first = order.first else { return nil }
        let y = Dictionary(marks.map { ($0.title, $0.y) }, uniquingKeysWith: { a, _ in a })
        let line = height / 3
        var reading = first
        for row in order where !atTop {
            if case .section(let title) = row, let top = y[title], top <= line { reading = row }
        }
        if let picked, let p = order.firstIndex(of: picked), let r = order.firstIndex(of: reading), p > r,
           case .section(let title) = picked, let top = y[title], top >= -1, top < height {
            return picked
        }
        return reading
    }
}
