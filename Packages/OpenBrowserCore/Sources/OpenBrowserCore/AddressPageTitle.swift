import Foundation

/// The page title beside a sidebar or split-pane address. It never takes space from the domain.
public enum AddressPageTitle {
    public static func suffix(for item: SidebarItem?, host: String, settings: AppSettings) -> String {
        // A renamed tab keeps the document title. A failed load keeps the previous page's title on disk.
        guard let item, item.errorPageTitle == nil, let tab = item.tab else { return "" }
        return suffix(tab.savedTitle, url: tab.url, host: host, settings: settings)
    }

    /// Page text is a secondary label. Keep the address itself intact for editing and copying.
    public static func suffix(_ title: String, url: String, host: String, settings: AppSettings) -> String {
        guard settings.showPageTitlesInAddressBar, !host.isEmpty, !title.isEmpty, LittleAddress.host(of: url) != nil else { return "" }
        let scalars = title.unicodeScalars.filter { !$0.properties.isBidiControl }
        let clean = String(scalars).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !clean.isEmpty, bare(clean) != bare(url),
              clean.caseInsensitiveCompare(host) != .orderedSame,
              clean.caseInsensitiveCompare("www." + host) != .orderedSame else { return "" }
        return " / " + clean
    }

    /// An address without its scheme and trailing slash, as Chromium names a page until its title comes.
    private static func bare(_ address: String) -> Substring {
        let rest = address.range(of: "://").map { address[$0.upperBound...] } ?? address[...]
        return rest.hasSuffix("/") ? rest.dropLast() : rest
    }

    /// A short title can fit in full. Longer titles need room for a few letters before the fade.
    public static func fitsTitle(width: Double, remaining: Double) -> Bool {
        width > 0 && remaining >= min(width, 48)
    }
}
