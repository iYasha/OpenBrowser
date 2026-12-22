import OpenBrowserCore
import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var browser: BrowserViewController?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let directory = LaunchOptions.dataDirectory
        let browser = BrowserViewController(store: TabStore(directory: directory), settings: MobileSettingsStore(directory: directory))
        let window = UIWindow(windowScene: scene)
        window.rootViewController = browser
        // Tests and screenshots can ask for one appearance whatever the device's is.
        if let style = LaunchOptions.appearance { window.overrideUserInterfaceStyle = style }
        window.makeKeyAndVisible()
        self.window = window
        self.browser = browser
        let context = connectionOptions.urlContexts.first
        // `-OpenBrowserOpenLink` stands in for a link another app launches OpenBrowser with, for a test (#2119).
        let opened = context?.url ?? LaunchOptions.openLink
        if let action = opened.flatMap(LaunchAction.init(link:)) {
            // A link that launches OpenBrowser gets the same check as one while it runs (#1242).
            LaunchAction.pending = action.fromLink(sourceApplication: context?.options.sourceApplication)
        } else if let url = LaunchOptions.openURL ?? opened?.absoluteString {
            browser.loadViewIfNeeded()
            browser.open(url)
            // A link from another app opens to its page, not under the search sheet (#2119).
            browser.launchedWithLink = opened != nil
        }
        if let action = (connectionOptions.shortcutItem?.type ?? LaunchOptions.value("OpenBrowserShortcut")).flatMap(LaunchAction.init(shortcutType:)) {
            LaunchAction.pending = action
        }
    }

    /// A home-screen quick action while the app is running.
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        guard let action = LaunchAction(shortcutType: shortcutItem.type) else { return completionHandler(false) }
        LaunchAction.perform(action)
        completionHandler(true)
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        guard let context = URLContexts.first else { return }
        let url = context.url
        if url.scheme == "openbrowser" {
            guard let action = LaunchAction(link: url) else { return }
            LaunchAction.perform(action.fromLink(sourceApplication: context.options.sourceApplication))
            return
        }
        browser?.open(url.absoluteString)
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        browser?.store.saveHistories()
        browser?.store.saveNow()
    }
}

/// What a test run passes on the command line: `-OpenBrowserDataDir <path>` for a data folder of its own
/// (`fresh` for an empty one), `-OpenBrowserOpenURL <address>` to start on a page, `-OpenBrowserOpenLink <address>` to launch with a link as another app does, `-OpenBrowserType <text>` to
/// start with that typed in the search field, `-OpenBrowserSearch NO` to launch without the search sheet,
/// `-OpenBrowserFakeModel YES` for canned answers in place of the on-device model, `-OpenBrowserSummarize YES`
/// to summarize the first page once it has loaded, `-OpenBrowserSyncDir <folder>` for the folder the Mac's
/// sidebar syncs into (`demo` for a made-up sidebar with two Spaces), `-OpenBrowserFakeVoice <text>` for
/// what voice search hears instead of the microphone (`-OpenBrowserShowVoice YES` holds the voice overlay
/// up with it, for a screenshot), `-OpenBrowserOnboarding YES` to show onboarding on a test's data folder,
/// `-OpenBrowserCountHaptics YES` to count every tick: the bar's buttons and the page menu's controls in
/// their accessibility value, and pull to refresh's in the hidden total (PressHaptics). `-OpenBrowserHoldPill YES`
/// for the New Tab pill to stay pressed in, as under a finger.
enum LaunchOptions {
    /// The argument after `-<name>` on the command line, exactly as given. (UserDefaults would
    /// read it as a property list and drop quotes from it.)
    static func value(_ name: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-" + name), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    /// Worked out once: every store of a launch shares the folder.
    static let dataDirectory: URL = {
        guard let value = LaunchOptions.value("OpenBrowserDataDir") else { return TabStore.defaultDirectory }
        if value == "fresh" {
            return FileManager.default.temporaryDirectory.appendingPathComponent("OpenBrowser-\(UUID().uuidString)", isDirectory: true)
        }
        return URL(fileURLWithPath: value, isDirectory: true)
    }()

    static var openURL: String? { LaunchOptions.value("OpenBrowserOpenURL") }
    /// `-OpenBrowserOpenLink <address>`: launches as another app's link does ("open in default browser"), not as a test's start page.
    static var openLink: URL? { LaunchOptions.value("OpenBrowserOpenLink").flatMap(URL.init(string:)) }
    static var typedText: String? { LaunchOptions.value("OpenBrowserType") }
    static var skipsSearch: Bool { LaunchOptions.value("OpenBrowserSearch") == "NO" }
    /// `-OpenBrowserOpenTo spaces` (or `search`): App Settings ▸ Open To for this launch, for a test.
    static var opensTo: MobileOpenTo? { LaunchOptions.value("OpenBrowserOpenTo").flatMap(MobileOpenTo.init(rawValue:)) }
    static var fakeModel: Bool { fakeModelMode != nil }
    /// `-OpenBrowserFakeModel YES` answers from the page's own sentences; `REFUSES` refuses Summarize's typed
    /// answer and writes the plain one (#1294); `DECLINES` refuses both.
    static var fakeModelMode: FakeModel? { LaunchOptions.value("OpenBrowserFakeModel").flatMap(FakeModel.init(rawValue:)) }
    enum FakeModel: String {
        case answers = "YES"
        case refusesTyped = "REFUSES"
        case declines = "DECLINES"
    }
    /// First launch shows onboarding; a test's own data folder skips it unless `-OpenBrowserOnboarding YES`.
    static func showsOnboarding(seen: Bool) -> Bool {
        if let asked = LaunchOptions.value("OpenBrowserOnboarding") { return asked == "YES" }
        return !seen && LaunchOptions.value("OpenBrowserDataDir") == nil
    }

    static var fakeVoice: String? { LaunchOptions.value("OpenBrowserFakeVoice") }
    /// `-OpenBrowserFakeWallet YES`: Wallet takes only passes Apple's certificate chain signed, so a test's passes are offered in a
    /// plain alert that says how many would go to Wallet (DownloadManager.walletSheet).
    static var fakesWallet: Bool { LaunchOptions.value("OpenBrowserFakeWallet") == "YES" }
    static var showsVoiceOverlay: Bool { LaunchOptions.value("OpenBrowserShowVoice") == "YES" }
    /// `-OpenBrowserHoldConnecting YES` keeps the Spaces sheet on "Connecting", for a screenshot.
    static var holdsConnecting: Bool { LaunchOptions.value("OpenBrowserHoldConnecting") == "YES" }
    /// `-OpenBrowserHoldPill YES` keeps the New Tab pill pressed in, as under a finger, for a test to measure.
    static var holdsPill: Bool { LaunchOptions.value("OpenBrowserHoldPill") == "YES" }
    static var summarizesFirstPage: Bool { LaunchOptions.value("OpenBrowserSummarize") == "YES" }
    /// `-OpenBrowserAIState off|preparing|unsupported` stands in for Apple Intelligence's state in tests.
    static var aiState: MobileAIState? {
        switch LaunchOptions.value("OpenBrowserAIState") {
        case "off": return .turnedOff
        case "preparing": return .preparing
        case "unsupported": return .unsupported
        case "ready": return .ready
        default: return nil
        }
    }

    /// `-OpenBrowserAppearance dark` or `light`.
    static var appearance: UIUserInterfaceStyle? {
        switch LaunchOptions.value("OpenBrowserAppearance") {
        case "dark": return .dark
        case "light": return .light
        default: return nil
        }
    }
}
