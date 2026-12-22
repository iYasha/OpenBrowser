import AppKit
import OpenBrowserCEF

/// During a custom full-screen entry, deliver typing to the new bar's field editor before AppKit
/// can discard it on the way to the key window (#1318).
@objc(OpenBrowserDesktopApplication)
final class OpenBrowserDesktopApplication: OpenBrowserApplication {
    override func sendEvent(_ event: NSEvent) {
        // The bar drawn in its browser window (#1927) has the keys there: the event is the browser window's.
        if event.type == .keyDown, isActive,
           let panel = event.overlayOrWindow as? CommandBarPanel, panel.isKeyWindow,
           let host = panel.parent?.windowController as? MainWindowController,
           host.acceptsEarlyTyping, host.openCommandPanel === panel,
           event.modifierFlags.isDisjoint(with: [.command, .control, .function]), event.characters?.isEmpty == false,
           let editor = panel.firstResponder as? NSTextView, editor.isFieldEditor {
            if let window = panel.hostWindow { window.sendEvent(event) } else { panel.sendEvent(event) }
            return
        }
        super.sendEvent(event)
    }
}

// A web app's launcher that started this OpenBrowser names the data folder its app belongs to (#2072): a copy of OpenBrowser on a folder
// of its own comes back on that folder, not on the default one, before anything reads the data folder.
if let folder = WebAppLaunch.dataFolder(arguments: CommandLine.arguments, environment: ProcessInfo.processInfo.environment,
                                        defaultFolder: AppPaths.defaultSupportDir.path) {
    setenv("OPENBROWSER_DATA_DIR", folder, 1)
}
if CommandLine.arguments.dropFirst().first == ChromiumFilterLists.origin { ChromiumFilterLists.watch() }
// Chromium's DevTools pipe (extension buttons' popups) can only use descriptors 3 and 4: hold them before AppKit
// or anything else opens a file, and let go just before Chromium starts (#752).
let pipeDescriptorsAtLaunch = DevToolsPipeDescriptors.reserve()

// A staged update run once before it is installed, so macOS has checked the new bundle by the
// time the user starts it (UpdatePrewarm). Nothing else of OpenBrowser runs; the exit status says whether
// macOS let this copy load OpenBrowser Framework (crash-update-relaunch-library-denied).
if ProcessInfo.processInfo.environment[UpdatePrewarm.environmentKey] == "1" { exit(StagedUpdateFiles.prewarmStatus()) }

switch MCPCommandLine.bridgeLaunch(arguments: CommandLine.arguments) {
case .connect(let path):
    MCPConnection.bridge(path: path)
case .usage(let message):
    _ = MCPConnection.write(Data((message + "\n").utf8), to: STDERR_FILENO)
    exit(MCPCommandLine.Exit.usage.rawValue)
case .notBridge:
    break
}
// The agent tools from a shell, one command per connection (MCPCommandLine), on the browser's own socket.
if CommandLine.arguments.count >= 2, CommandLine.arguments[1] == "--cli" {
    MCPConnection.command(Array(CommandLine.arguments.dropFirst(2)),
                          path: AppPaths.file("mcp.sock").path,
                          readOnlyPath: { AppPaths.readOnlyFile("mcp.sock").path })
}

// The prebuilt bridge takes Chromium arguments from NSProcessInfo. Supply
// these before AppKit starts, also for Finder launches of the ad hoc build.
let forbidden = ["use-mock-keychain", "no-sandbox", "single-process", "disable-site-isolation-trials",
                 "disable-web-security", "enable-crash-reporter", "enable-crash-reporter-for-testing",
                 "force-enable-metrics-reporting", "enable-metrics-reporting"]
for argument in CommandLine.arguments.dropFirst() where argument.hasPrefix("-") {
    if forbidden.contains(String(argument.drop(while: { $0 == "-" }).prefix(while: { $0 != "=" }))) {
        NSLog("OpenBrowser: refused insecure launch switch")
        exit(1)
    }
}
let protections = ["--disable-breakpad", "--disable-crash-reporter", "--metrics-recording-only", "--site-per-process"]
if !CommandLine.arguments.dropFirst().starts(with: protections) {
    let args = [CommandLine.arguments[0]] + protections + Array(CommandLine.arguments.dropFirst())
    var argv = args.map { strdup($0) } + [nil]
    guard let executable = Bundle.main.executablePath else { exit(1) }
    execv(executable, &argv)
    exit(1)
}

// `OpenBrowser 'ext+container:…'` from a shell (#1716): handed to OpenBrowser through macOS, as `open` would, before anything of OpenBrowser starts.
ContainerLinkOpen.handOverFromCommandLine(Array(CommandLine.arguments.dropFirst()))

// The pinned framework reads these environment variables by their
// upstream names. Only pass values explicitly supplied to OpenBrowser.
for suffix in ["DATA_DIR", "TEST_BACKGROUND", "TEST_PASTEBOARD", "AUTH_SERVER_ALLOWLIST"] {
    if let value = getenv("OPENBROWSER_" + suffix) {
        setenv("CRA_" + suffix, value, 1)
    } else {
        unsetenv("CRA_" + suffix)
    }
}

MainActor.assumeIsolated {
    // Start-up phases count from here, before AppDelegate decodes the data folder's files.
    AutoFillHeuristics.install()
    Perf.launch()
    // OpenBrowser's own text in the Mac's language (#240), before the first menu or window is made.
    OpenBrowserLocalization.installAtLaunch()
    // Order matters: the bridge's NSApplication (OpenBrowserApplication) must exist before Chromium
    // initializes, and Chromium must be initialized before any browser is made.
    let app = OpenBrowserDesktopApplication.shared
    // An installed site's app opened on its own: OpenBrowser runs it with no Dock icon, as Safari's web apps run with no browser
    // in the Dock (#2334). Before AppKit finishes launching, so the icon never appears.
    if !MenuBarMode.showsInDockAtLaunch(startedByAppLauncher: WebAppLaunch.startedByLauncher(arguments: CommandLine.arguments)) {
        app.setActivationPolicy(.accessory)
    }
    let delegate = AppDelegate()
    app.delegate = delegate
    // And stays OpenBrowser's: Chrome's AppController, made on first use, would take it (#2069).
    ChromeAppController.keepOut()
    Perf.phase("storeLoaded")

    // The newest copy of OpenBrowser runs: an older install opens a newer one, and an older
    // OpenBrowser holding the profile quits rather than receiving this launch (NewestCopy).
    NewestCopy.openNewerInstalledCopy()
    NewestCopy.replaceOlderRunningCopy()

    // The icon picked in Settings, before the Dock first shows the running app.
    AppIconManager.shared.applyAtLaunch()

    // Passwords and cookies staged by the import go into the profile while no
    // Chromium has it open: before initializing, and only when no other OpenBrowser runs.
    // The run loop has not started, so the list can still hold an OpenBrowser that just quit.
    let me = ProcessInfo.processInfo.processIdentifier
    // No other OpenBrowser runs at all: OpenBrowser's Keychain item and the performance recorder are the Mac's, not a folder's.
    let noOtherOpenBrowser = !NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").contains(where: { $0.processIdentifier != me && kill($0.processIdentifier, 0) == 0 })
    // No other OpenBrowser has this data folder open (Chromium's profile lock in it): another OpenBrowser with a folder of its own,
    // such as a test copy while the installed OpenBrowser runs, leaves it to this one (DataFolderOwner, #299).
    let lockTarget = try? FileManager.default.destinationOfSymbolicLink(atPath: AppPaths.chromiumCache.appendingPathComponent("SingletonLock").path)
    var hostBytes = [CChar](repeating: 0, count: 256)
    let host = gethostname(&hostBytes, hostBytes.count) == 0 ? String(cString: hostBytes) : ""
    let profileIsFree = DataFolderOwner.isFree(lockTarget: lockTarget, host: host, me: me) { kill($0, 0) == 0 }
    OpenBrowserLog.startSession(owner: profileIsFree)
    // Cookies and passwords move from the mock keychain to OpenBrowser's Keychain item first,
    // staged imports included, so everything below writes with the key Chromium reads.
    do {
        try SafeStorage.prepare(profileIsFree: profileIsFree)
    } catch {
        let reason = (error as? SafeStorage.Failure)?.rawValue ?? "Could not access the profile’s storage files."
        NSLog("OpenBrowser: %@", reason)
        if ProcessInfo.processInfo.environment["OPENBROWSER_TEST_BACKGROUND"] != "1" {
            AppDialog(title: "OpenBrowser couldn’t unlock your profile", message: reason).runModal()
        }
        exit(1)
    }
    if profileIsFree {
        let profile = AppPaths.chromiumCache.appendingPathComponent("Default", isDirectory: true)
        if CredentialImport.hasPending { CredentialImport.applyPending(root: AppPaths.chromiumCache) }
        CredentialImport.repairImportedCookies(profileDir: profile)
        // WebKit's data for a deleted profile goes with its Chromium folder (PageEngines).
        ProfileCleanup.removed = { name in MainActor.assumeIsolated { WebKitStores.removeProfile(folderName: name) } }
        ProfileCleanup.run()
        // Agents' empty profiles (tab_open clean=true) from an earlier run: Chromium held them open until it quit.
        ProfileCleanup.remove(MCPCleanProfile.leftovers(in: ProfileCleanup.chromiumFolders))
    }

    // Claude in Chrome pauses while only some profiles are open to agents (Discussion #1183).
    NativeMessagingHosts.setProfileAccess(MCPServer.shared.profileAccess)
    NativeMessagingHosts.link(into: AppPaths.chromiumCache)

    let extensions = ExtensionStore.loadList(profileIsFree: profileIsFree)
    var paths = extensions.paths
    var scopes = extensions.profiles
    if profileIsFree {
        do {
            paths.append(try ChromiumFilterLists.install())
            scopes = scopes.map { $0 + ",*" }
        } catch { OpenBrowserLog.note("network filter setup failed: " + error.localizedDescription) }
    }
    OpenBrowserCEFRuntime.setExtensionPaths(paths, profiles: scopes)
    if let p = extensions.profiles { OpenBrowserLog.note("extension profiles: \(p)") }

    // Chromium's language follows macOS as in Chrome and Arc: it picks the voice for speech
    // without a lang (#167), Chromium's own pages and dialogs, and pages' default date format.
    let framework = EngineFramework.bundleURL
    let locale = ChromiumLocale.pick(available: framework.flatMap { Bundle(url: $0) }?.localizations ?? [],
                                     preferredLanguages: Locale.preferredLanguages)
    OpenBrowserLog.note("chromium locale: \(locale ?? "en-US (default)") for \(Locale.preferredLanguages.prefix(3).joined(separator: ","))")
    // macOS's own parts of OpenBrowser (open and save panels, the menu items it adds) take the bundle's language: one of
    // Chromium's, which Info.plist declares as Arc's bundle does (#2077, bundle-language scenario).
    OpenBrowserLog.note("bundle language: \(Bundle.main.preferredLocalizations.first ?? "-")")
    OpenBrowserLog.note("openbrowser language: \(L10n.language)\(L10n.catalog.rejected.isEmpty ? "" : ", \(L10n.catalog.rejected.count) translations left out")")
    let useChromeStyle = ProcessInfo.processInfo.environment["OPENBROWSER_CHROME_STYLE"] == "1"
    // Freed last, right before the pipe is made (as runMessageLoop starts).
    let freed = DevToolsPipeDescriptors.release()
    OpenBrowserLog.note(DevToolsPipeDescriptors.logLine(found: pipeDescriptorsAtLaunch, freed: freed))
    // OpenBrowser.app replaced while this OpenBrowser started: the new copy opens instead of Chrome stopping on its files.
    ReplacedAtLaunch.check()
    let started = OpenBrowserCEFRuntime.initialize(withCachePath: AppPaths.chromiumCache.path,
                                           userAgentProduct: "",
                                           logPath: AppPaths.log.path,
                                           locale: locale,
                                           useChromeStyle: useChromeStyle,
                                           useMockKeychain: false)
    // Chromium didn't start: another OpenBrowser is running and got our command line (just activate it), or it failed.
    @MainActor func didNotStart() -> Never {
        if OpenBrowserCEFRuntime.anotherInstanceWasNotified() {
            NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "io.github.iyasha.openbrowser")
                .first { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }?
                .activate()
            exit(0)
        }
        let alert = AppDialog(title: "OpenBrowser couldn’t start Chromium",
                              message: L10n.tr("Chromium failed to initialize. See \(AppPaths.log.path)."))
        alert.runModal()
        exit(1)
    }
    if !started { didNotStart() }

    // Once Chromium is up, inside runMessageLoop.
    var ready = false
    OpenBrowserCEFRuntime.whenReady {
        ready = true
        ChromiumFilterLists.finishStartupProfileInstall()
        ChromiumBluetoothCache.install()
        ChromiumDockTile.install()
        ChromiumHistorySwipe.install()
        ChromiumQuitCancel.install { delegate.quitWasCancelled() }

        // Only now: the "another OpenBrowser is running" and failed-start exits above leave no session marker.
        Perf.phase("chromiumStarted")
        let info = Bundle.main.infoDictionary
        // Spelled out with their types: as one interpolated expression this line took the compiler about a second, on
        // every build (main.swift's top-level code is type-checked whenever the module is).
        let shortVersion: String = info?["CFBundleShortVersionString"] as? String ?? "dev"
        let bundleVersion: String = info?["CFBundleVersion"] as? String ?? "?"
        let recording: Bool = PerfSessionRules.recording(setting: delegate.store.settings.perfRecording,
                                                         environment: ProcessInfo.processInfo.environment)
        PerfRecorder.configure(owner: profileIsFree && noOtherOpenBrowser,
                               recording: recording,
                               config: .init(folder: AppPaths.file("Perf"), chromiumFolder: AppPaths.chromiumCache),
                               openbrowserVersion: "\(shortVersion) (\(bundleVersion))",
                               chromiumVersion: OpenBrowserCEFRuntime.chromiumVersion(), onboarding: delegate.needsOnboarding)

        // Belt and braces: Chromium's run loop drives NSApplication and should call
        // applicationDidFinishLaunching, but bootstrapping is idempotent either way.
        DispatchQueue.main.async { delegate.bootstrapIfNeeded() }
        HitchMonitor.startIfRequested()
    }
    // Chromium features for this macOS (ChromiumStartFeatures): no occlusion checker on 27 (#848), macOS's share
    // picker from 15 (#1194), installed sites' notifications under their own icons (#2071).
    let productVersion: String = {
        var size = 0
        guard sysctlbyname("kern.osproductversion", nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var bytes = [CChar](repeating: 0, count: size)
        guard sysctlbyname("kern.osproductversion", &bytes, &size, nil, 0) == 0 else { return "" }
        return String(cString: bytes)
    }()
    let macOS = ChromiumStartFeatures.macOSMajor(environment: ProcessInfo.processInfo.environment,
                                                 actual: ChromiumStartFeatures.major(productVersion: productVersion)
                                                     ?? ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
    // Page banners on UNUserNotificationCenter only where macOS can name the app: elsewhere it raises and OpenBrowser ends.
    let notificationsUsable = ChromiumStartFeatures.notificationCenterUsable(bundleIdentifier: Bundle.main.bundleIdentifier,
                                                                             bundlePath: Bundle.main.bundlePath)
    if !notificationsUsable { OpenBrowserLog.note("Notifications: macOS can't read OpenBrowser's bundle identifier; page banners are off") }
    OpenBrowserCEFRuntime.setEnabledFeatures(ChromiumStartFeatures.launch(
        macOSMajor: macOS, notificationCenterUsable: notificationsUsable, upstreamEngine: EngineFramework.name == "Cra Framework"
    ))
    OpenBrowserCEFRuntime.runMessageLoop()
    if !ready { didNotStart() }
    PerfRecorder.quit()
    // A log that ends without this line ended in a crash or a forced quit.
    OpenBrowserLog.note("OpenBrowser quits")
    OpenBrowserLog.flush()
    delegate.applicationWillShutdown()
    OpenBrowserCEFRuntime.shutdown()
}
