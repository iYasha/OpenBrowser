import Accelerate
import CryptoKit
import Foundation
import NaturalLanguage
import SQLite3

/// Confined to SemanticHistoryService's serial queue, including all model calls.
/// One database per profile. The disk cache never owns the history itself. Only
/// a live history row can supply an address and title for a search result.
final class SemanticHistoryIndex: @unchecked Sendable {
    struct Hit: Sendable {
        let entry: HistoryEntry
        let relevance: Double
    }

    private let file: URL
    private let history: URL
    private var db: OpaquePointer?
    private var models: [NLLanguage: NLEmbedding] = [:]
    private var recent: [Data: (url: String, visited: Date)] = [:]
    // A pending batch can hold an old snapshot, and Chromium may not have
    // committed a deletion yet. Never let these rows undo a user's delete.
    private var deleted = Set<Data>()
    private var cleared: [BrowsingDataClear.Range] = []

    init(file: URL, history: URL) {
        self.file = file
        self.history = history
    }

    deinit { sqlite3_close(db) }

    private func open() -> Bool {
        if db != nil { return true }
        let directory = file.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                     attributes: [.posixPermissions: 0o700])
        } catch { return false }
        guard sqlite3_open_v2(file.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK,
              sqlite3_exec(db, """
                PRAGMA secure_delete=ON;
                CREATE TABLE IF NOT EXISTS pages (
                    key BLOB PRIMARY KEY, history_id INTEGER, visited REAL NOT NULL,
                    model TEXT NOT NULL, fingerprint BLOB NOT NULL, enriched INTEGER NOT NULL, vectors BLOB NOT NULL, domains BLOB NOT NULL
                ) WITHOUT ROWID;
                """, nil, nil, nil) == SQLITE_OK else {
            sqlite3_close(db)
            db = nil
            return false
        }
        return true
    }

    private func execute(_ sql: String, _ bindings: [Any?] = []) {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(statement) }
        SQLite.bind(statement, bindings)
        sqlite3_step(statement)
    }

    func remove(_ url: String) {
        let key = digest(url)
        deleted.insert(key)
        recent[key] = nil
        if open() { execute("DELETE FROM pages WHERE key=?", [key]) }
    }

    /// Hash each parent domain too, so excluding example.com also drops its
    /// subdomains without retaining site names in the cache.
    private func domains(_ address: String) -> Data {
        var host = (SemanticHistory.site(address) ?? "")[...]
        var data = Data()
        while !host.isEmpty {
            data.append(digest(String(host)))
            guard let dot = host.firstIndex(of: ".") else { break }
            host = host[host.index(after: dot)...]
        }
        return data
    }

    func exclude(_ sites: [String]) {
        guard open() else { return }
        for site in sites { execute("DELETE FROM pages WHERE instr(domains,?) > 0", [digest(site)]) }
        recent = recent.filter { SemanticHistory.allows($0.value.url, excluding: sites) }
    }

    func clear(_ range: BrowsingDataClear.Range) {
        cleared.append(range)
        recent = recent.filter { !range.contains($0.value.visited) }
        guard open() else { return }
        switch range {
        case .allTime:
            execute("DELETE FROM pages")
        case .since(let date): execute("DELETE FROM pages WHERE visited >= ?", [date.timeIntervalSince1970])
        case .before(let date): execute("DELETE FROM pages WHERE visited < ?", [date.timeIntervalSince1970])
        }
    }

    func close() {
        sqlite3_close(db)
        db = nil
        recent.removeAll()
        models.removeAll()
        resetBackfill()
    }

    func resetBackfill() {
        deleted.removeAll()
        cleared.removeAll()
    }

    private func digest(_ s: String) -> Data { Data(SHA256.hash(data: Data(s.utf8))) }

    /// Chromium keeps an exclusive lock. As in SearchEngines.readKeywords, take
    /// a fresh read-only handle for each bounded read, never a write lock.
    private func openHistory() -> OpaquePointer? {
        var source: OpaquePointer?
        guard let path = history.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              sqlite3_open_v2("file:\(path)?immutable=1", &source, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            sqlite3_close(source)
            return nil
        }
        return source
    }

    private func rows(_ source: OpaquePointer, where condition: String) -> [(Int64, HistoryEntry)]? {
        SQLite.checkedRows(source, """
            SELECT id,url,title,visit_count,last_visit_time FROM urls
            WHERE hidden=0 AND visit_count>0 AND last_visit_time>0 AND \(condition)
            """)?.compactMap { row in
                guard let id = row["id"] as? Int64, let url = row["url"] as? String, let time = row["last_visit_time"] as? Int64 else { return nil }
                return (id, HistoryEntry(url: url, title: row["title"] as? String ?? "",
                                         lastVisit: ImportedTypedHistory.chromiumDate(time),
                                         visitCount: Int(row["visit_count"] as? Int64 ?? 1)))
            }
    }

    private func mayBackfill(_ entry: HistoryEntry, excluding sites: [String]) -> Bool {
        !cleared.contains { $0.contains(entry.lastVisit) } &&
            (deleted.isEmpty || !deleted.contains(digest(entry.url))) && SemanticHistory.allows(entry.url, excluding: sites)
    }

    /// Backfill in short batches so typing doesn't queue behind a large import.
    func backfill(before cursor: Int64, excluding sites: [String]) -> Int64? {
        guard let source = openHistory() else { return nil }
        defer { sqlite3_close(source) }
        guard let batch = rows(source, where: "id < \(cursor) ORDER BY id DESC LIMIT 32"), !batch.isEmpty, open() else { return nil }
        execute("BEGIN")
        defer { execute("COMMIT") }
        for (id, entry) in batch where mayBackfill(entry, excluding: sites) {
            index(entry, id: id)
        }
        return batch.last?.0
    }

    func backfill(_ entries: [HistoryEntry], excluding sites: [String]) {
        guard open() else { return }
        execute("BEGIN")
        defer { execute("COMMIT") }
        for entry in entries where mayBackfill(entry, excluding: sites) {
            index(entry)
        }
    }

    private func model(for text: String) -> (String, NLEmbedding)? {
        let language = NLLanguageRecognizer.dominantLanguage(for: text) ?? .english
        if models[language] == nil { models[language] = NLEmbedding.sentenceEmbedding(for: language) }
        guard let model = models[language] else { return nil }
        return ("\(language.rawValue):\(model.revision):\(model.dimension)", model)
    }

    /// Quantize each passage independently. Its norm is recomputed on search.
    private func encode(_ passages: [String], with model: NLEmbedding) -> Data? {
        var data = Data()
        for passage in passages {
            guard let vector = model.vector(for: passage), vector.count == model.dimension,
                  let peak = vector.map(abs).max(), peak > 0, peak.isFinite else { return nil }
            for value in vector {
                guard value.isFinite else { return nil }
                data.append(UInt8(bitPattern: Int8((value / peak * 127).rounded())))
            }
        }
        return data
    }

    func index(_ entry: HistoryEntry, id: Int64? = nil, description: String = "", text: String = "") {
        guard open() else { return }
        let key = digest(entry.url)
        recent[key] = id == nil ? (entry.url, entry.lastVisit) : nil
        let enriched = !text.isEmpty || !description.isEmpty
        let passages = SemanticHistory.passages(url: entry.url, title: entry.title, description: description, text: text)
        // Refresh older captures on the next visit even if the text didn't
        // change. Version 1 detected language from the first 512 raw characters.
        let fingerprint = digest((enriched ? "v2\u{0}" : "") + passages.joined(separator: "\u{0}"))
        let visited = entry.lastVisit.timeIntervalSince1970
        var lookup: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT history_id,visited,fingerprint,enriched,model FROM pages WHERE key=?", -1, &lookup, nil) == SQLITE_OK else { return }
        SQLite.bind(lookup, [key])
        var reuse = false
        var existingID: Int64?
        if sqlite3_step(lookup) == SQLITE_ROW {
            if sqlite3_column_type(lookup, 0) != SQLITE_NULL { existingID = sqlite3_column_int64(lookup, 0) }
            if existingID != nil { recent[key] = nil }
            let known = sqlite3_column_blob(lookup, 2).map { Data(bytes: $0, count: Int(sqlite3_column_bytes(lookup, 2))) }
            let version = String(cString: sqlite3_column_text(lookup, 4)).split(separator: ":")
            let current = version.count == 3 && NLEmbedding.currentSentenceEmbeddingRevision(for: NLLanguage(rawValue: String(version[0]))) == Int(version[1])
            // A metadata-only pass must never downgrade a page we have actually read.
            let samePage = id == nil || existingID == nil || existingID == id
            reuse = samePage && current && (known == fingerprint || (!enriched && sqlite3_column_int(lookup, 3) != 0))
            if reuse && (id == nil || existingID == id) && sqlite3_column_double(lookup, 1) >= visited {
                sqlite3_finalize(lookup)
                return
            }
        }
        sqlite3_finalize(lookup)
        if let id, let existingID, existingID != id { execute("DELETE FROM pages WHERE key=?", [key]) }
        if reuse {
            execute("UPDATE pages SET history_id=coalesce(?,history_id), visited=max(visited,?) WHERE key=?", [id, visited, key])
            return
        }
        let sample = ([entry.title] + passages.dropFirst()).joined(separator: " ")
        guard let (name, embedding) = model(for: sample), let vectors = encode(passages, with: embedding) else { return }
        execute("INSERT OR REPLACE INTO pages VALUES(?,?,?,?,?,?,?,?)",
                [key, id ?? existingID, visited, name, fingerprint, enriched, vectors, domains(entry.url)])
    }

    func search(_ query: String, history local: [String: HistoryEntry], excluding sites: [String], profile: UUID? = nil) -> [Hit] {
        guard open(), let (name, model) = model(for: query), let vector = model.vector(for: query),
              vector.count == model.dimension else { return [] }
        let floats = vector.map(Float.init)
        let magnitude = sqrt(vDSP.sumOfSquares(floats))
        guard magnitude > 0 else { return [] }
        let unit = vDSP.divide(floats, magnitude)
        var buffer = [Float](repeating: 0, count: model.dimension)
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT key,history_id,vectors FROM pages WHERE model=?", -1, &statement, nil) == SQLITE_OK else { return [] }
        SQLite.bind(statement, [name])
        var best: [(similarity: Float, key: Data, id: Int64?)] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let count = Int(sqlite3_column_bytes(statement, 2))
            guard count > 0, count % model.dimension == 0, count <= 4 * model.dimension,
                  let blob = sqlite3_column_blob(statement, 2) else { continue }
            var similarity: Float = 0
            for i in 0..<(count / model.dimension) {
                let bytes = blob.advanced(by: i * model.dimension).assumingMemoryBound(to: Int8.self)
                vDSP_vflt8(bytes, 1, &buffer, 1, vDSP_Length(model.dimension))
                let norm = sqrt(vDSP.sumOfSquares(buffer))
                if norm > 0 { similarity = max(similarity, vDSP.dot(unit, buffer) / norm * SemanticHistory.weight(i)) }
            }
            guard SemanticHistory.relevance(similarity) > 0, best.count < 40 || similarity > best.last!.similarity else { continue }
            guard let bytes = sqlite3_column_blob(statement, 0) else { continue }
            let key = Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, 0)))
            best.append((similarity, key, sqlite3_column_type(statement, 1) == SQLITE_NULL ? nil : sqlite3_column_int64(statement, 1)))
            best.sort { $0.similarity > $1.similarity }
            if best.count > 40 { best.removeLast() }
        }
        sqlite3_finalize(statement)

        // Revalidate the winning ids against Chromium. A visit deleted in chrome://history
        // must not come back via a stale vector, even if its row id has been reused.
        let ids = best.compactMap(\.id)
        var engine: [Int64: HistoryEntry] = [:]
        let source = best.isEmpty ? nil : openHistory()
        defer { sqlite3_close(source) }
        if !ids.isEmpty, let source {
            guard let found = rows(source, where: "id IN (\(ids.map(String.init).joined(separator: ",")))") else { return [] }
            engine = Dictionary(uniqueKeysWithValues: found)
        }
        var hits: [Hit] = []
        for item in best {
            let entry: HistoryEntry
            if let id = item.id {
                guard let page = engine[id], digest(page.url) == item.key else {
                    if source != nil { execute("DELETE FROM pages WHERE key=?", [item.key]) }
                    continue
                }
                entry = page
            } else {
                guard let url = recent[item.key]?.url, let page = local[url],
                      CommandBarProfileScope.suggests(page, on: profile) else { continue }
                // A new visit may have preceded Chromium's commit. Attach its
                // id once available so native history deletions also take effect.
                if let source { attachHistoryID(url, key: item.key, source: source) }
                entry = page
            }
            guard SemanticHistory.allows(entry.url, excluding: sites) else { continue }
            hits.append(Hit(entry: entry, relevance: SemanticHistory.relevance(item.similarity)))
        }
        return hits
    }

    private func attachHistoryID(_ url: String, key: Data, source: OpaquePointer) {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(source, "SELECT id FROM urls WHERE url=? AND hidden=0 AND visit_count>0", -1, &statement, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(statement) }
        SQLite.bind(statement, [url])
        if sqlite3_step(statement) == SQLITE_ROW {
            execute("UPDATE pages SET history_id=? WHERE key=?", [sqlite3_column_int64(statement, 0), key])
            recent[key] = nil
        }
    }
}
