import Compression
import Foundation

/// A shared folder travels as compressed JSON in a local app link.
/// Version 1 uses base64url and never loads the contained sites on receipt.
///
///     {"v":1,"t":"Trip","i":[{"t":"Flights","u":"https://…"},{"t":"Hotels","i":[…]}]}
public enum FolderShareLink {
    public static let prefix = "openbrowser://folder#"
    public static let version = 1
    /// Names past this are cut, so one long page title doesn't make the link longer than it needs.
    public static let titleLimit = 120

    public indirect enum Node: Equatable, Sendable {
        case link(title: String, url: String)
        case folder(title: String, items: [Node])
    }

    public struct Folder: Equatable, Sendable {
        public var title: String
        public var items: [Node]

        public init(title: String, items: [Node]) {
            self.title = title
            self.items = items
        }

        /// How many links the folder holds, subfolders included.
        public var linkCount: Int { Self.count(items) }

        private static func count(_ nodes: [Node]) -> Int {
            nodes.reduce(0) { n, node in
                switch node {
                case .link: n + 1
                case .folder(_, let items): n + count(items)
                }
            }
        }
    }

    // MARK: From the sidebar

    /// The folder as it is shared: its tabs in sidebar order, a split's tabs in its place, a
    /// subfolder (or tab group) as a folder of its own. Only web pages go in (openbrowser://, file:// and
    /// the like mean nothing to someone else), and a subfolder with none is left out.
    public static func folder(_ item: SidebarItem, children: (UUID) -> [SidebarItem]) -> Folder {
        Folder(title: clip(item.title ?? "") ?? L10n.tr("Folder"), items: nodes(under: item.id, children: children))
    }

    private static func nodes(under id: UUID, children: (UUID) -> [SidebarItem]) -> [Node] {
        children(id).flatMap { child -> [Node] in
            if child.isSplit { return nodes(under: child.id, children: children) }
            if child.isFolder {
                let inner = nodes(under: child.id, children: children)
                return inner.isEmpty ? [] : [.folder(title: clip(child.title ?? "") ?? L10n.tr("Folder"), items: inner)]
            }
            guard let tab = child.tab, let url = webURL(tab.liveItemURL ?? (tab.savedURL.isEmpty ? tab.url : tab.savedURL)) else { return [] }
            return [.link(title: title(of: child, tab: tab, url: url), url: url)]
        }
    }

    /// A folder tab is pinned, so it shares its pinned page under that page's name: the name the
    /// user gave it, else the title its page reported, else the host.
    private static func title(of item: SidebarItem, tab: TabData, url: String) -> String {
        let page = tab.url == tab.savedURL ? tab.savedTitle : (tab.homeTitle ?? "")
        return clip(item.title ?? "") ?? clip(page) ?? URL(string: url)?.host ?? url
    }

    /// Share N Items… on tabs picked in the sidebar (#356). Arc made an arc.net folder of the
    /// selection titled "N Items" (Arc 1.17x, 12 Nov 2026: "2 Items", "A Folder from <name>"); OpenBrowser
    /// puts the picks in a folder link of their own with that title, so the site's page opens it as
    /// it opens a shared folder. Each pick shares the page
    /// it is on now, as Copy URLs does (without trackers), under the name the sidebar shows; a pick
    /// that isn't a web page is left out. A picked folder (#1972) goes in as a folder of its own, as Share Folder… shares
    /// it (`children`), and counts as one item.
    public static func picked(_ items: [SidebarItem], children: (UUID) -> [SidebarItem] = { _ in [] }) -> Folder {
        let nodes: [Node] = items.compactMap { item in
            if item.isFolder {
                let inner = Self.nodes(under: item.id, children: children)
                return inner.isEmpty ? nil : .folder(title: clip(item.title ?? "") ?? L10n.tr("Folder"), items: inner)
            }
            guard let tab = item.tab, let url = webURL(CleanURL.withoutTrackers(tab.liveItemURL ?? tab.url)) else { return nil }
            return .link(title: clip(item.displayTitle) ?? URL(string: url)?.host ?? url, url: url)
        }
        return Folder(title: L10n.tr("\(nodes.count) Items"), items: nodes)
    }

    // MARK: The link

    /// The link to copy, or nil for a folder with no web pages in it.
    public static func url(for folder: Folder) -> String? {
        guard folder.linkCount > 0 else { return nil }
        let wire = Wire(v: version, t: folder.title, u: nil, i: folder.items.map(Wire.init))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let json = try? encoder.encode(wire),
              let deflated = try? (json as NSData).compressed(using: .zlib) as Data
        else { return nil }
        let link = prefix + base64URL(deflated)
        return folder.linkCount <= 250 && json.count <= 2_000_000 && link.utf8.count <= 1_000_000 ? link : nil
    }

    /// Reads a shared link back, as the site's page does. Anything that isn't a version-1 folder
    /// link is nil, and a link that isn't a web page is dropped, whoever made the link.
    public static func folder(from link: String) -> Folder? {
        guard link.hasPrefix(prefix), link.utf8.count <= 1_000_000,
              let data = data(base64URL: String(link.dropFirst(prefix.count))),
              let json = unpack(data),
              let wire = try? JSONDecoder().decode(Wire.self, from: json), wire.v == version
        else { return nil }
        let folder = Folder(title: clip(wire.t) ?? L10n.tr("Folder"), items: (wire.i ?? []).compactMap(node))
        return folder.linkCount > 0 ? folder : nil
    }

    /// A small untrusted link must not allocate an unlimited expansion.
    private static func unpack(_ data: Data) -> Data? {
        var bytes = [UInt8](repeating: 0, count: 2_000_001)
        let capacity = bytes.count
        let size = data.withUnsafeBytes { buffer -> Int in
            guard let input = buffer.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return compression_decode_buffer(&bytes, capacity, input, data.count, nil, COMPRESSION_ZLIB)
        }
        guard size > 0, size < capacity else { return nil }
        return Data(bytes.prefix(size))
    }

    private static func node(_ wire: Wire) -> Node? {
        if let items = wire.i {
            let inner = items.compactMap(node)
            return inner.isEmpty ? nil : .folder(title: clip(wire.t) ?? L10n.tr("Folder"), items: inner)
        }
        guard let url = wire.u.flatMap(webURL) else { return nil }
        return .link(title: clip(wire.t) ?? URL(string: url)?.host ?? url, url: url)
    }

    // MARK: Helpers

    /// The key names are one letter each: they are in every link.
    private struct Wire: Codable {
        var v: Int?
        var t: String
        var u: String?
        var i: [Wire]?

        init(v: Int?, t: String, u: String?, i: [Wire]?) {
            self.v = v
            self.t = t
            self.u = u
            self.i = i
        }

        init(_ node: Node) {
            switch node {
            case .link(let title, let url): self.init(v: nil, t: title, u: url, i: nil)
            case .folder(let title, let items): self.init(v: nil, t: title, u: nil, i: items.map(Wire.init))
            }
        }
    }

    static func webURL(_ string: String) -> String? {
        guard let parts = URLComponents(string: string), let scheme = parts.scheme?.lowercased(),
              scheme == "https" || scheme == "http", parts.host?.isEmpty == false
        else { return nil }
        return string
    }

    static func clip(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return trimmed.count > titleLimit ? String(trimmed.prefix(titleLimit - 1)) + "…" : trimmed
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func data(base64URL text: String) -> Data? {
        var s = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        s += String(repeating: "=", count: (4 - s.count % 4) % 4)
        return Data(base64Encoded: s)
    }
}
