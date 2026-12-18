import Foundation

/// What a `openbrowser://` link opened from outside the app may do. `openbrowser://voice` starts voice search, the
/// microphone listening at once; only OpenBrowser's own widget may ask for that. Any other app, web page or
/// message gets the search sheet without the microphone (`openbrowser://search`).
///
/// iOS names the app a link came from (`UIOpenURLContext.options.sourceApplication`) only when it
/// belongs to the same developer team, and gives nil for everyone else, Safari and Messages
/// included. So nil is outside. Before #1242 nil counted as OpenBrowser's own, and the check ran only while
/// the app was running: a link that launched OpenBrowser started the microphone whatever sent it.
public enum MobileLaunchLink {
    /// The bundle identifiers of the app and its extensions all start with this.
    public static let ownBundlePrefix = "io.github.iyasha.openbrowser"

    /// Whether a link opened by `sourceApplication` comes from OpenBrowser itself or its widget.
    public static func isOwn(sourceApplication: String?) -> Bool {
        guard let source = sourceApplication else { return false }
        return source == ownBundlePrefix || source.hasPrefix(ownBundlePrefix + ".")
    }

    /// Whether a link from `sourceApplication` may start the microphone: only OpenBrowser's own.
    public static func mayStartMicrophone(sourceApplication: String?) -> Bool {
        isOwn(sourceApplication: sourceApplication)
    }
}
