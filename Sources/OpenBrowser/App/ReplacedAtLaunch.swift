import AppKit
import OpenBrowserCEF

/// OpenBrowser.app replaced while this OpenBrowser starts (AppReplacedAtLaunch, crash-app-replaced-at-launch): run just before Chrome
/// starts. Returns when the engine is whole; otherwise waits for the copy that replaces this one, opens it and quits.
@MainActor
enum ReplacedAtLaunch {
    static func check() {
        guard let frameworks = Bundle.main.privateFrameworksPath else { return }
        let own = AppReplacedAtLaunch.engineData(frameworks: frameworks, framework: EngineFramework.name,
                                                 version: OpenBrowserCEFRuntime.chromiumVersion())
        let environment = ProcessInfo.processInfo.environment
        let reopened = environment[AppReplacedAtLaunch.reopenedKey] == "1"
        var step = AppReplacedAtLaunch.atLaunch(engineWhole: FileManager.default.fileExists(atPath: own), reopened: reopened)
        guard step != .start else { return }
        OpenBrowserLog.note("the engine's files are gone (\(own)): OpenBrowser.app is being replaced, \(reopened ? "quits" : "waits for the new copy")")
        let installed = AppReplacedAtLaunch.engineData(frameworks: frameworks, framework: EngineFramework.name, version: nil)
        let began = Date()
        while step == .wait {
            Thread.sleep(forTimeInterval: AppReplacedAtLaunch.interval)
            let whole = FileManager.default.fileExists(atPath: installed)
                && FileManager.default.isExecutableFile(atPath: Bundle.main.executablePath ?? "")
            step = AppReplacedAtLaunch.whileWaiting(installedWhole: whole, waited: Date().timeIntervalSince(began))
        }
        if step == .reopen, reopen(environment: environment) {
            OpenBrowserLog.note("the new copy is in place: OpenBrowser opens it and quits")
            exit(0)
        }
        OpenBrowserLog.note("OpenBrowser.app wasn't whole again in \(Int(AppReplacedAtLaunch.patience)) s: OpenBrowser quits without starting")
        _ = AppDialog(title: L10n.tr("OpenBrowser was replaced while it opened"), message: L10n.tr("Open OpenBrowser again.")).runModal()
        exit(0)
    }

    /// The copy now at OpenBrowser's place, once this one has gone: by its binary for a OpenBrowser on a data folder of its own
    /// (OPENBROWSER_DATA_DIR, with its arguments), else through macOS, as AppDelegate.relaunch does.
    private static func reopen(environment: [String: String]) -> Bool {
        let custom = environment["OPENBROWSER_DATA_DIR"] != nil
        let target = custom ? (Bundle.main.executablePath ?? "") : Bundle.main.bundlePath
        let arguments = custom ? Array(CommandLine.arguments.dropFirst()) : []
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        let start = custom ? "exec \"$2\"" : "exec /usr/bin/open \"$2\""
        p.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; " + start + " \"${@:3}\"",
                       "openbrowser-reopen", String(ProcessInfo.processInfo.processIdentifier), target] + arguments
        var env = MCPAgentLaunch.relaunchEnvironment(environment)
        env[AppReplacedAtLaunch.reopenedKey] = "1"
        p.environment = env
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return false }
        return true
    }
}
