import Foundation

/// The pages visited in the browser an import came from, typed or not (GitHub #1761, giladgd: "the browsing history
/// that Arc has makes a meaningful difference" to ⌘T). Arc's own import brings a Chromium browser's history; OpenBrowser's
/// brought only the addresses typed there (ImportedTypedHistory, #809), so a page reached by a link or a search, read
/// every day in Arc, was one ⌘T knew nothing of in OpenBrowser. The pages visited last now come over as well, into history.json
/// on the OpenBrowser profile their spaces landed on, where ⌘T's history rows read them.
///
/// They come without a typed count: ⌘T's typed completion (TypedCompletion) still completes a site's name only to the
/// addresses typed in the other browser, as #809 made it.
public enum ImportedVisitHistory {
    /// The pages one profile brings, visited last first. OpenBrowser's history keeps 5000 pages in all, so a profile's import
    /// leaves room for the typed ones (ImportedTypedHistory.limit) and for what is browsed in OpenBrowser afterwards.
    public static let limit = 3000

    /// The query a Chromium History answers with the rows to bring: more than `limit`, as rows that aren't web pages
    /// (chrome://, file://, a search engine's own scheme) are left out after it.
    public static let query = """
        SELECT url, title, typed_count, visit_count, last_visit_time FROM urls
        WHERE hidden = 0 AND visit_count > 0 ORDER BY last_visit_time DESC LIMIT \(limit * 2)
        """

    /// The same rows from a Firefox or Zen places.sqlite: every page visited, its typed count left at 0.
    public static let firefoxQuery = """
        SELECT url, title, visit_count, last_visit_date, 0 AS typed_count FROM moz_places
        WHERE hidden = 0 AND visit_count > 0 ORDER BY last_visit_date DESC LIMIT \(limit * 2)
        """

    /// The entries `rows` add to or change in `history`, visited on `profile` (nil: Default). Only web pages count, at
    /// most `limit` of them, those visited last. An address OpenBrowser already has keeps the larger visit count and the later
    /// visit, and its typed count, so importing the same browser twice changes nothing the second time; rows OpenBrowser counts
    /// under one address (a bare host and its "/") add up.
    public static func merging(_ rows: [ImportedTypedHistory.Row], into history: [String: HistoryEntry],
                               profile: UUID?) -> [HistoryEntry] {
        let recent = rows.filter { $0.visitCount > 0 }.sorted { $0.lastVisit > $1.lastVisit }
        return ImportedTypedHistory.merge(recent, into: history, profile: profile, typed: false, limit: limit)
    }
}
