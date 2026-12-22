import Foundation

/// A site installed as an app (Discussion #470) opened while OpenBrowser is quit. Its launcher in Applications ▸ OpenBrowser Apps is
/// Chrome's app shim: finding no browser running, it starts OpenBrowser the way Chrome's starts Chrome
/// (AppShimController::FindOrLaunchChrome), hidden, with Chromium's --no-startup-window and the data folder it
/// belongs to (--user-data-dir), then asks it for the app's window (#2072).
public enum WebAppLaunch {
    /// Chromium's switch for a start without a browser window, which only a web app's launcher gives OpenBrowser (OpenBrowser's own
    /// starts and restarts give it none; OpenBrowser hands Chromium its own copy of the switch, after the ones it was given).
    public static let noStartupWindow = "--no-startup-window"
    static let userDataDir = "--user-data-dir="

    /// Whether a web app's launcher started this OpenBrowser, from its command line.
    public static func startedByLauncher(arguments: [String]) -> Bool {
        arguments.dropFirst().contains(noStartupWindow)
    }

    /// The data folder (OPENBROWSER_DATA_DIR) for a OpenBrowser a web app's launcher started, when that isn't the default one: the
    /// launcher names Chromium's folder in it (`<folder>/Chromium`). nil keeps what the environment says: OPENBROWSER_DATA_DIR
    /// when it is set, the default folder (`defaultFolder`) otherwise. A copy of OpenBrowser on a folder of its own (a test
    /// copy, a second OpenBrowser) came back on the default folder, another OpenBrowser's data. Folders compare through symbolic links,
    /// as Chromium names its own (#906).
    public static func dataFolder(arguments: [String], environment: [String: String], defaultFolder: String) -> String? {
        if let own = environment["OPENBROWSER_DATA_DIR"], !own.isEmpty { return nil }
        guard let chromium = arguments.dropFirst().last(where: { $0.hasPrefix(userDataDir) }).map({ String($0.dropFirst(userDataDir.count)) }),
              !chromium.isEmpty else { return nil }
        let url = URL(fileURLWithPath: chromium, isDirectory: true).standardizedFileURL
        guard url.lastPathComponent == "Chromium" else { return nil }
        let folder = url.deletingLastPathComponent()
        let resolved = { (u: URL) in u.resolvingSymlinksInPath().path }
        return resolved(folder) == resolved(URL(fileURLWithPath: defaultFolder, isDirectory: true).standardizedFileURL) ? nil : folder.path
    }

    /// Whether a running app is the launcher of a site this OpenBrowser installed as an app: Chrome names each launcher
    /// `<OpenBrowser's bundle identifier>.app.<app id>` (`.app.<profile>-<app id>` for a profile's app,
    /// web_app::GetBundleIdentifierForShim), and it runs while the app has a window open (#2334). Its Info.plist names
    /// the app's folder in the data folder it belongs to (CrAppModeUserDataDir, `launcherAppFolder`): another OpenBrowser
    /// under the same identifier on another folder (a test copy) has launchers of its own, which aren't this one's.
    public static func isAppLauncher(bundleID: String?, openbrowserBundleID: String, launcherAppFolder: String? = nil,
                                     chromiumFolder: String? = nil) -> Bool {
        guard let bundleID, !openbrowserBundleID.isEmpty else { return false }
        let prefix = openbrowserBundleID + ".app."
        guard bundleID.hasPrefix(prefix), bundleID.count > prefix.count else { return false }
        guard let launcherAppFolder, !launcherAppFolder.isEmpty, let chromiumFolder, !chromiumFolder.isEmpty else { return true }
        let resolved = { (path: String) in URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL.resolvingSymlinksInPath().path }
        return resolved(userDataFolder(ofLauncherAppFolder: launcherAppFolder)) == resolved(chromiumFolder)
    }

    /// Whether OpenBrowser opens a running launcher's Info.plist to see whose it is: only in an Applications folder, where Chrome
    /// makes them. In a folder macOS protects (an app dragged to the Desktop, a disk) that read alone would ask the person
    /// "OpenBrowser would like to access files in your Desktop folder", so a launcher there counts by its identifier (#2334).
    public static func readsInfo(ofLauncherAt path: String) -> Bool {
        let folders = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL.pathComponents.dropLast()
        guard let applications = folders.firstIndex(of: "Applications") else { return false }
        return Set(folders[..<applications]).isDisjoint(with: ["Desktop", "Documents", "Downloads", "Mobile Documents", "Volumes"])
    }

    /// Whether a running launcher stands for an app that is open: it has a Dock icon. Chrome also runs a launcher in the
    /// background, with no window and no icon, to post the site's notifications under its own name (#2071,
    /// AppShimManager::LaunchShimInBackgroundMode), for as long as one is in Notification Center: that isn't an open app,
    /// and OpenBrowser waiting for it would stay hidden with nothing to show for it (#2334).
    public static func isOpenApp(hasDockIcon: Bool) -> Bool { hasDockIcon }

    /// Whether a OpenBrowser an app's launcher started, hidden, shows its browser windows when it is unhidden: with a Dock icon a
    /// person did it (the icon clicked, ⌘⇥); with none it was macOS, or Show All in another app's menu (#2334).
    public static func unhidingShowsBrowser(hasDockIcon: Bool) -> Bool { hasDockIcon }

    /// How long a OpenBrowser an app's launcher started waits for that app before it quits: a launcher that ended while OpenBrowser was
    /// starting would leave it running hidden with no app (#2334).
    public static let waitForItsApp: TimeInterval = 60

    /// Chromium's user data folder from a launcher's CrAppModeUserDataDir, which is the app's own folder in it:
    /// `<user data>/<profile>/Web Applications/<app>`, three folders down (GetMultiProfileAppDataDir).
    public static func userDataFolder(ofLauncherAppFolder folder: String) -> String {
        var url = URL(fileURLWithPath: folder, isDirectory: true).standardizedFileURL
        for _ in 0..<3 { url = url.deletingLastPathComponent() }
        return url.path
    }
}
