/// Sparkle's current step and the controls it makes available in System ▸ About.
public enum UpdatePhase: Equatable, Sendable {
    public struct Release: Equatable, Sendable {
        public let version: String
        public let build: String
        public var notesHTML: String?

        public init(version: String, build: String, notesHTML: String? = nil) {
            self.version = version
            self.build = build
            self.notesHTML = notesHTML
        }
    }

    case idle
    case checking
    case upToDate
    case found(Release, downloaded: Bool)
    case downloading(received: UInt64, expected: UInt64)
    case extracting
    case readyToInstall
    case installing
    case failed(String)

    public enum Action: String, Sendable {
        case check = "Check for Updates…"
        case cancel = "Cancel"
        case update = "Update"
        case relaunch = "Install and Relaunch"
    }

    public var action: Action? {
        switch self {
        case .idle, .upToDate, .failed: .check
        case .checking, .downloading: .cancel
        case .found(_, downloaded: false): .update
        case .found(_, downloaded: true), .readyToInstall: .relaunch
        case .extracting, .installing: nil
        }
    }

    public var status: String? {
        switch self {
        case .idle: nil
        case .checking: "Checking for updates…"
        case .upToDate: "Your browser is up to date."
        case .found(let release, downloaded: false): "OpenBrowser \(release.version) is available."
        case .found(let release, downloaded: true): "OpenBrowser \(release.version) is ready to install."
        case .downloading: "Downloading update…"
        case .extracting: "Preparing update…"
        case .readyToInstall: "Ready to install."
        case .installing: "Installing update…"
        case .failed(let message): message
        }
    }

    /// Sparkle tears down its session as soon as a result is acknowledged. Leave the
    /// result visible until another check starts, but clear cancelled work and offers.
    public var afterDismissal: Self {
        switch self {
        case .upToDate, .failed: self
        default: .idle
        }
    }
}
