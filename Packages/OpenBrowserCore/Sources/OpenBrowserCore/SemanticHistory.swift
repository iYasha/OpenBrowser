import Foundation

/// Policy shared by the command bar, the history index and the AI settings.
public enum SemanticHistory {
    public enum Change {
        case settings, imported, delete(String, UUID?), clear(BrowsingDataClear.Range), removeProfile(UUID)
    }

    public static func query(_ input: String) -> String? {
        let q = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard q.utf8.count <= 512, !q.contains("://"), !TypedURL.looksLikeURL(q) else { return nil }
        let words = q.split(whereSeparator: \.isWhitespace).filter { $0.filter(\.isLetter).count >= 2 }
        return words.count >= 2 ? q : nil
    }

    public static func site(_ input: String) -> String? {
        let text = input.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(where: \.isWhitespace),
              let url = URL(string: text.contains("://") ? text : "https://" + text),
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil else { return nil }
        let name = host.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !name.isEmpty, name.utf8.count <= 253, !name.contains(".."), !name.contains("*") else { return nil }
        return name
    }

    public static func allows(_ address: String, excluding sites: [String]) -> Bool {
        guard AskOnPageContent.supportsURL(address), let host = site(address), !host.isEmpty else { return false }
        return !sites.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// Give the opening sentence its own vector. A copied sentence can score
    /// below the match threshold if surrounded by headings and unrelated text.
    public static func passages(url: String, title: String, description: String = "", text: String = "") -> [String] {
        guard let address = URL(string: url), let host = address.host else { return [] }
        let parts: [Substring] = address.path.split(whereSeparator: { !$0.isLetter })
        let path = parts.filter { $0.count > 1 && $0.count < 32 }.prefix(12).joined(separator: " ")
        func clean(_ s: String) -> String {
            s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        let metadata = [String(title.prefix(200)), host, path, String(description.prefix(320))]
            .map(clean).filter { !$0.isEmpty }.joined(separator: " ")
        var passages = [String(metadata.prefix(640))]
        let lines = text.split(whereSeparator: \.isNewline).map { clean(String($0)) }.filter { !$0.isEmpty }
        let headings = lines.filter { $0.hasPrefix("# ") || $0.hasPrefix("## ") }
            .prefix(5).map { $0.drop(while: { $0 == "#" || $0 == " " }) }.joined(separator: " ")
        var paragraphs = lines.filter { !$0.hasPrefix("#") && $0.count >= 20 }
        if let first = paragraphs.first {
            first.enumerateSubstrings(in: first.startIndex..., options: .bySentences) { sentence, _, range, stop in
                stop = true
                guard let sentence, (20...420).contains(sentence.count) else { return }
                passages.append(clean(sentence))
                paragraphs[0] = String(first[range.upperBound...])
            }
        }
        let body = paragraphs.joined(separator: " ")
        var passage = String(headings.prefix(200))
        for word in body.split(separator: " ") {
            if passage.count + word.count > 420 && !passage.isEmpty {
                passages.append(passage)
                if passages.count == 4 { return passages }
                passage = ""
            }
            if !passage.isEmpty { passage += " " }
            passage += word.prefix(420)
        }
        if !passage.isEmpty { passages.append(passage) }
        return passages
    }

    public static func weight(_ position: Int) -> Float {
        position == 0 ? 1 : position == 1 ? 0.95 : 0.9
    }

    /// Initial conservative cutoffs for Apple's sentence embeddings. A weak nearest
    /// neighbour should leave the current results alone, even on an empty list.
    public static func relevance(_ similarity: Float) -> Double {
        guard similarity.isFinite, similarity >= 0.52 else { return 0 }
        if similarity >= 0.75 { return 70 }
        return similarity >= 0.62 ? 60 : 45
    }

    /// The current tab has no navigation benefit. Only surface it when the
    /// content match is at least moderate, so a weak match can't crowd out a visit.
    public static func suggestCurrentTab(relevance: Double) -> Bool { relevance >= 60 }

    public struct Match: Equatable {
        public let score: Double
        public let semanticOnly: Bool
    }

    /// Preserve the existing history threshold and behavior for all ordinary queries.
    public static func match(keyword: Double, semantic: Double, behavior: Double) -> Match? {
        if keyword < 30 {
            guard semantic > 0 else { return nil }
            return Match(score: semantic + min(behavior, 6), semanticOnly: true)
        }
        return Match(score: max(keyword, semantic) + (semantic > 0 ? 10 : 0) + behavior, semanticOnly: false)
    }

    /// Only two purely semantic suggestions may occupy the first five positions.
    public static func limit<Row>(_ rows: [Row], semanticOnly: (Row) -> Bool) -> [Row] {
        var first: [Row] = [], later: [Row] = []
        var count = 0
        for row in rows {
            if first.count >= CommandBarRowWindow.visibleRows { later.append(row); continue }
            if semanticOnly(row) {
                if count == 2 { later.append(row); continue }
                count += 1
            }
            first.append(row)
        }
        // If the list has no other rows to fill the first five, don't promote the overflow.
        return first.count == CommandBarRowWindow.visibleRows ? first + later : first
    }
}
