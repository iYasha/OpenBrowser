/// Public project links shared by the Mac and iPhone apps.
public enum SiteLinks {
    public static let repository = "https://github.com/iYasha/openbrowser"
    public static let help = repository + "#using-openbrowser"
    public static let privacy = repository + "#privacy-and-storage"
    public static let protectedMedia = repository + "#protected-media"
    public static let releases = repository + "/releases"
    public static let issues = repository + "/issues"
}

/// A nil URL denotes a command handled by the app, also available in the command bar.
public enum HelpMenuLinks {
    public struct Link: Equatable, Sendable {
        public let title: String
        public let url: String?
    }

    public static let all: [Link] = [
        Link(title: L10n.tr("OpenBrowser Help"), url: SiteLinks.help),
        Link(title: L10n.tr("Release Notes"), url: nil),
        Link(title: L10n.tr("Report an Issue…"), url: SiteLinks.issues),
        Link(title: L10n.tr("Star OpenBrowser on GitHub"), url: SiteLinks.repository),
    ]
}
