import Foundation

/// The Dock's `persistent-apps` list (com.apple.dock), as OpenBrowser reads it to tell whether the Dock keeps OpenBrowser (Settings ▸
/// System ▸ About's Dock row). OpenBrowser only reads the list: adding itself meant rewriting the Dock's preferences and
/// restarting the Dock, which on macOS 26 could leave a Mac with no Dock, wallpaper or ⌘Tab (#1962). The Dock's own
/// Options ▸ Keep in Dock is how OpenBrowser stays in it, as with every app.
public enum DockTiles {
    /// What Settings says while the Dock doesn't keep OpenBrowser.
    public static let keepInDockHint = L10n.tr("Control-click its Dock icon, then Options ▸ Keep in Dock.")

    public static func bundleID(of tile: [String: Any]) -> String? {
        (tile["tile-data"] as? [String: Any])?["bundle-identifier"] as? String
    }

    public static func contains(bundleID id: String, in apps: [[String: Any]]) -> Bool {
        !id.isEmpty && apps.contains { bundleID(of: $0) == id }
    }
}
