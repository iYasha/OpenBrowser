import AppKit
import OpenBrowserCEF

/// File ▸ Install Page as App… (Discussion #470): the page in front becomes an app of its own, with a window, a Dock
/// icon and a ⌘-Tab entry, on the page's profile. Any site installs, as with Safari's Add to Dock: the engine reads
/// the site's manifest when it has one, and otherwise the page's title and icon. OpenBrowser's dialog asks for the name.
@MainActor
extension PageCommands {
    static func installApp(_ host: PageCommandHost) {
        guard let b = host.commandBrowser, let window = host.commandWindow, let page = host.commandPage else { return }
        guard page.url.hasPrefix("http://") || page.url.hasPrefix("https://") else {
            host.showCommandToast("Only a Website Installs as an App", action: nil)
            return
        }
        b.prepareAppInstall { [weak host, weak window, weak b] info in
            MainActor.assumeIsolated {
                guard let host, let window, let b else { return }
                guard let info else {
                    OpenBrowserLog.note("install app: the engine can't install \(page.url)")
                    host.showCommandToast("This Page Can’t Be Installed", action: nil)
                    return
                }
                let read = info["name"] as? String ?? page.title
                let suggested = WebAppName.suggested(title: read, url: info["startURL"] as? String ?? page.url)
                OpenBrowserLog.note("install app: \(info["hasManifest"] as? Bool == true ? "manifest" : "no manifest"), name \"\(read)\" → \"\(suggested)\", scope \(info["scope"] as? String ?? "?")")
                ask(name: suggested, icon: (info["icon"] as? Data).flatMap(NSImage.init(data:)), over: window) { name in
                    b.finishAppInstall(named: name) { appID in
                        MainActor.assumeIsolated {
                            guard let name else { return }
                            OpenBrowserLog.note("install app: \(appID.map { "installed \($0)" } ?? "failed") as \"\(name)\"")
                            host.showCommandToast(appID == nil ? "Couldn’t Install \(name)" : "Installed \(name)", action: nil)
                            guard let appID else { return }
                            // Opened at once, as Chrome and Safari open a site they just made an app.
                            _ = OpenBrowserCEFRuntime.launchApp(appID, profilePath: b.profilePath)
                            InstalledApps.shared.reload()
                        }
                    }
                }
            }
        }
    }

    /// The sheet: the app's icon, its name to edit, Install and Cancel (AppDialog.installApp). `done` gets the cleaned
    /// name, or nil.
    private static func ask(name: String, icon: NSImage?, over window: NSWindow, done: @escaping (String?) -> Void) {
        let dialog = AppDialog.installApp(name: name, icon: icon)
        dialog.present(over: window) { response in
            done(response == .alertFirstButtonReturn ? dialog.input.flatMap(WebAppName.cleaned) : nil)
        }
    }
}
