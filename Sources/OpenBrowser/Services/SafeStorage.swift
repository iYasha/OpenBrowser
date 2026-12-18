import CryptoKit
import Foundation
import Security
import SQLite3

/// The service must match the staged Chromium binary. Both ad hoc and signed
/// builds use the login Keychain. The dev build has a separate service.
enum SafeStorage {
    static let service = Bundle.main.bundleIdentifier == "io.github.iyasha.openbrowser.dev"
        ? "OpenBrowser Test" : "OpenBrowser Safe"
    static let account = "Chromium"
    private(set) static var key: Data?

    private static let root = AppPaths.chromiumCache
    private static let marker = root.appendingPathComponent("OpenBrowser Storage")
    private static let pending = root.appendingPathComponent("OpenBrowser Storage.pending")
    private static let metaKey = "openbrowser_safe_storage"
    private static let databases = ["Cookies", "Network/Cookies", "Extension Cookies", "Safe Browsing Cookies",
                                    "Login Data", "Login Data For Account", "Web Data", "Account Web Data"]

    enum Failure: String, Error {
        case framework = "The Chromium framework has the wrong Keychain service. Rebuild the app."
        case busy = "Close the other copy using this profile and try again."
        case storage = "Could not read or create the profile’s Keychain item. Unlock the login Keychain and allow access."
        case mismatch = "The profile belongs to a different Keychain item. Restore the original item or use the matching app."
        case migration = "Could not finish encrypting this profile. Close other copies and check disk space and permissions."
    }

    /// Bind the profile to its original random secret before modifying any
    /// databases. A pending binding lets us resume after an interrupted commit.
    static func prepare(profileIsFree: Bool) throws {
        let offsetFile = Bundle.main.url(forResource: "StorageServiceOffset", withExtension: "txt")
        guard let binary = EngineFramework.binaryURL,
              frameworkMatches(binary, offsetFile: offsetFile) else { throw Failure.framework }
        let fm = FileManager.default
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let fd = open(root.appendingPathComponent("OpenBrowser Storage.lock").path, O_CREAT | O_RDWR, 0o600)
        guard fd >= 0 else { throw Failure.storage }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { throw Failure.busy }
        guard !fm.fileExists(atPath: root.appendingPathComponent("Cra Safe Storage").path) else { throw Failure.mismatch }
        let ready = fm.fileExists(atPath: marker.path)
        let resuming = fm.fileExists(atPath: pending.path)
        guard ready || profileIsFree else { throw Failure.busy }
        guard let secret = keychainSecret(allowCreation: !ready && !resuming),
              Data(base64Encoded: secret)?.count == 16 else { throw Failure.storage }
        let binding = Data(SHA256.hash(data: Data((service + "\0" + secret).utf8)))
        let newKey = ChromiumCrypto.key(fromSecret: secret)
        if ready || resuming {
            guard try Data(contentsOf: ready ? marker : pending) == binding else { throw Failure.mismatch }
        }
        if !ready {
            if !resuming { try binding.write(to: pending, options: .atomic) }
            guard migrate(to: newKey) else { throw Failure.migration }
            try fm.moveItem(at: pending, to: marker)
        }
        key = newKey
    }

    /// The item's secret, made the way Chromium makes one (16 random bytes, base64) when
    /// there is none yet. OpenBrowser creates it, so macOS lets OpenBrowser read it without asking.
    private static func keychainSecret(allowCreation: Bool) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrAccount as String: account, kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data { return String(data: data, encoding: .utf8) }
        guard allowCreation, status == errSecItemNotFound else {
            NSLog("OpenBrowser: reading the \(service) Keychain item failed (\(status))")
            return nil
        }
        var bytes = [UInt8](repeating: 0, count: 16)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { return nil }
        let secret = Data(bytes).base64EncodedString()
        let item: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                   kSecAttrAccount as String: account, kSecAttrLabel as String: service,
                                   kSecValueData as String: Data(secret.utf8)]
        let added = SecItemAdd(item as CFDictionary, nil)
        guard added == errSecSuccess else {
            NSLog("OpenBrowser: creating the \(service) Keychain item failed (\(added))")
            return nil
        }
        return secret
    }

    static func frameworkMatches(_ binary: URL, offsetFile: URL?) -> Bool {
        guard let data = try? Data(contentsOf: binary, options: .alwaysMapped) else { return false }
        let name = Array("\(service)\0".utf8)
        // Only older bundles lack the offset. Never scan past a bad hint to find another match.
        guard let offsetFile else {
            return data.withUnsafeBytes { memmem($0.baseAddress, $0.count, name, name.count) != nil }
        }
        guard let text = try? String(contentsOf: offsetFile, encoding: .utf8),
              let offset = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)),
              offset >= 0, offset <= data.count - name.count else { return false }
        return data[offset..<(offset + name.count)].elementsEqual(name)
    }

    /// The public legacy secret is only used to read old rows. Each database
    /// commits its progress with its rows, since COMMIT can fail partway through.
    private static func migrate(to newKey: Data) -> Bool {
        let fm = FileManager.default
        let mockKey = ChromiumCrypto.key(fromSecret: "mock_password")
        // A tab container's folder keeps cookies and passwords too (#1535).
        guard let folders = try? fm.contentsOfDirectory(atPath: root.path) else { return false }
        let profiles = folders.filter(ChromiumProfileFolder.holdsSiteData)
        var open: [OpaquePointer] = []
        defer { open.forEach { sqlite3_close($0) } }
        var count = 0
        for profile in profiles {
            for name in databases {
                let path = root.appendingPathComponent(profile).appendingPathComponent(name).path
                guard fm.fileExists(atPath: path) else { continue }
                var db: OpaquePointer?
                guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK, let db else {
                    sqlite3_close(db)
                    NSLog("OpenBrowser: could not open \(profile)/\(name) to re-encrypt it")
                    return false
                }
                sqlite3_busy_timeout(db, 500)
                open.append(db)
                guard sqlite3_exec(db, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK,
                      let meta = SQLite.checkedRows(db, "SELECT key FROM meta WHERE key IN ('\(metaKey)', 'openbrowser_safe_storage')") else { return false }
                if !meta.isEmpty {
                    guard meta.first?["key"] as? String == metaKey else { return false }
                    continue
                }
                guard let n = reencrypt(db, from: mockKey, to: newKey),
                      sqlite3_exec(db, "INSERT INTO meta (key, value) VALUES ('\(metaKey)', 'keychain')", nil, nil, nil) == SQLITE_OK else {
                    NSLog("OpenBrowser: could not re-encrypt \(profile)/\(name)")
                    open.forEach { sqlite3_exec($0, "ROLLBACK", nil, nil, nil) }
                    return false
                }
                count += n
            }
        }
        guard CredentialImport.reencryptPending(from: mockKey, to: newKey) else {
            open.forEach { sqlite3_exec($0, "ROLLBACK", nil, nil, nil) }
            return false
        }
        for db in open where sqlite3_exec(db, "COMMIT", nil, nil, nil) != SQLITE_OK {
            NSLog("OpenBrowser: committing re-encrypted values failed: \(String(cString: sqlite3_errmsg(db)))")
            return false
        }
        NSLog("OpenBrowser: moved \(count) encrypted values to the \(service) Keychain item")
        return true
    }

    /// Fail on read, encryption or write errors. Never mark a partially
    /// converted database complete. Only query rowid for tables with v10 data.
    private static func reencrypt(_ db: OpaquePointer, from old: Data, to new: Data) -> Int? {
        func quote(_ name: String) -> String { "\"" + name.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        guard let tables = SQLite.checkedRows(db, "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'") else { return nil }
        var changed = 0
        for entry in tables {
            guard let name = entry["name"] as? String else { return nil }
            let table = quote(name)
            guard let columns = SQLite.checkedRows(db, "PRAGMA table_info(\(table))") else { return nil }
            for field in columns {
                guard let fieldName = field["name"] as? String else { return nil }
                let column = quote(fieldName)
                let query = "FROM \(table) WHERE typeof(\(column)) = 'blob' AND substr(\(column), 1, 3) = X'763130'"
                guard let matches = SQLite.checkedRows(db, "SELECT 1 \(query) LIMIT 1") else { return nil }
                if matches.isEmpty { continue }
                guard let rows = SQLite.checkedRows(db, "SELECT rowid AS r, \(column) AS v \(query)") else { return nil }
                for row in rows {
                    guard let rowid = row["r"] as? Int64, let blob = row["v"] as? Data,
                          let plain = ChromiumCrypto.decrypt(blob, key: old) else { return nil }
                    let encrypted = ChromiumCrypto.encrypt(plain, key: new)
                    guard ChromiumCrypto.decrypt(encrypted, key: new) == plain else { return nil }
                    var stmt: OpaquePointer?
                    guard sqlite3_prepare_v2(db, "UPDATE \(table) SET \(column) = ? WHERE rowid = ?", -1, &stmt, nil) == SQLITE_OK else { return nil }
                    SQLite.bind(stmt, [encrypted, rowid])
                    let done = sqlite3_step(stmt) == SQLITE_DONE && sqlite3_changes(db) == 1
                    sqlite3_finalize(stmt)
                    guard done else { return nil }
                    changed += 1
                }
            }
        }
        return changed
    }
}
