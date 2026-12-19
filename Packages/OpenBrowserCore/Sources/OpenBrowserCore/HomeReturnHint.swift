import Foundation

/// What Home's search bar says Return does, in place of its Go button (UI audit X1). The ⌘T bar has no button and opens
/// what is typed on Return, and Home's bar does the same: once there is something to open, Return's key cap shows at the
/// end of the bar's button row, after the site's name when Return searches a site ("Google ↩").
public struct HomeReturnHint: Equatable, Sendable {
    /// The key cap shows: something is typed, or a row other than the first is picked.
    public var shown: Bool
    /// The name before the cap: the site the picked search row searches. Nil for anything else.
    public var site: String?

    public init(shown: Bool, site: String?) {
        (self.shown, self.site) = (shown, site)
    }

    /// `searchHost`: the host of the picked row when it is a search ("www.google.com"), nil for any other row.
    public init(query: String, selectedIndex: Int, searchHost: String?) {
        shown = !query.trimmingCharacters(in: .whitespaces).isEmpty || selectedIndex > 0
        site = shown ? searchHost.map { FrequentSites.title(host: FrequentSites.hostKey("https://\($0)/") ?? $0, frontPageTitle: nil) } : nil
    }
}
