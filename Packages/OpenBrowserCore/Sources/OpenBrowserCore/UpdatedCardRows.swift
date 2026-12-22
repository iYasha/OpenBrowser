import Foundation

/// Links on the sidebar's update card.
public enum UpdatedCardRow: String, CaseIterable, Sendable {
    case whatsNew
    case issues
    case star

    public var url: String {
        switch self {
        case .whatsNew: SiteLinks.releases
        case .issues: SiteLinks.issues
        case .star: SiteLinks.repository
        }
    }

    /// Star on GitHub shows until it is clicked once: OpenBrowser can't see who starred, so the click
    /// stands in for it and the card stops asking.
    public static func rows(_ settings: AppSettings) -> [UpdatedCardRow] {
        allCases.filter { $0 != .star || !settings.askedToStar }
    }

    public var title: String {
        switch self {
        case .whatsNew: L10n.tr("What’s new")
        case .star: L10n.tr("Star on GitHub")
        case .issues: "Report an Issue"
        }
    }

    /// The SF Symbol on the row's tile.
    public var symbol: String {
        switch self {
        case .whatsNew: "heart"
        case .star: "star"
        case .issues: "exclamationmark.bubble"
        }
    }

    /// Route card links in the same way as addresses typed into the command bar.
    public func routedSpace(_ settings: AppSettings) -> UUID? {
        settings.space(forTypedURL: url)
    }

    /// The card's height for its rows: the title band, then 31.7 pt a row (Arc's 102 pt card
    /// with two).
    public static func cardHeight(rows: Int) -> Double {
        102 + Double(max(0, rows - 2)) * 31.7
    }
}

public extension AppSettings {
    /// The card's Star on GitHub row was clicked.
    mutating func answerStarRow() { askedToStar = true }
}
