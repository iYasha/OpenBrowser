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
        Link(title: "OpenBrowser Help", url: SiteLinks.help),
        Link(title: "Release Notes", url: nil),
        Link(title: "Report an Issue…", url: SiteLinks.issues),
        Link(title: "Star OpenBrowser on GitHub", url: SiteLinks.repository),
    ]
}
