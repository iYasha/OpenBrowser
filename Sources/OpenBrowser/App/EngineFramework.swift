import Foundation

/// The pinned upstream binary and a local source build use different bundle names.
enum EngineFramework {
    static var name: String {
        if let url = Bundle.main.privateFrameworksURL?.appendingPathComponent("OpenBrowser Framework.framework"),
           FileManager.default.fileExists(atPath: url.path) { return "OpenBrowser Framework" }
        return "Cra Framework"
    }

    /// Chromium chooses its installed web app directory at compile time.
    static var webAppsDirectory: String {
        name == "OpenBrowser Framework" ? "OpenBrowser Apps.localized" : "Cra Apps.localized"
    }

    /// The framework bundle.
    static var bundleURL: URL? {
        guard let url = Bundle.main.privateFrameworksURL?.appendingPathComponent("\(name).framework"),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    /// The framework's binary.
    static var binaryURL: URL? {
        bundleURL?.appendingPathComponent(name)
    }
}
