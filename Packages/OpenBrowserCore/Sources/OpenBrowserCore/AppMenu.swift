import Foundation

/// The menu bar's OpenBrowser menu between About OpenBrowser and Hide OpenBrowser, row for row as Arc's (read over
/// Accessibility, Arc 1.170, docs/arc-reverse-engineering.md "Check for Updates…"):
///
///     About Arc
///     ──
///     Settings…, Share Arc, Set as Default Browser
///     ──
///     Import from Another Browser…, Check for Updates…, Services ▸
///
/// Arc's Share Arc opens its "Share Arc with a friend" sheet on the window; OpenBrowser's Share OpenBrowser opens
/// Share OpenBrowser with a Friend (`ShareOpenBrowser`), the sheet Settings' first tab and the Library's gift button
/// open. Rows are key-action identifiers, so the command bar finds each one too. OpenBrowser adds Clear
/// Browsing Data… (Chrome's row), Connect an Agent… and keeps Import from Arc or Dia… where Arc has
/// Import from Another Browser…. Services ▸ ends the second section, as in Arc 1.178.2 (#2205): it is AppKit's
/// Services menu, and macOS sends Services and Shortcuts-app keyboard shortcuts to an app only through one.
public enum AppMenu {
    public static let sections: [[String]] = [
        ["settings", "shareOpenBrowser", "setDefaultBrowser", "clearBrowsingData"],
        ["importData", "connectAgent", "checkForUpdates"],
    ]
    /// The section Services ▸ ends.
    public static let servicesAfterSection = 1
    public static let servicesTitle = "Services"
}
