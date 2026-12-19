import Foundation

/// The first launch's onboarding (Ivan, Dec 2026): four steps in plain words under one progress bar, where Dia's order ran
/// to fourteen screens (cover, default browser, privacy, the browser, its export or password, spaces, extensions, the
/// progress tiles, the passwords' result, pinned tabs, personalization, outro). The import runs behind the last step, which
/// sums it up; Import from Arc or Dia… keeps every screen of the import.
public enum OnboardingStep: Int, CaseIterable, Comparable, Sendable {
    /// The cover, "A calmer way to browse".
    case welcome
    /// Default browser, open at login, and blocking ads and trackers, on one screen.
    case basics
    /// The browser to bring over, and the file or password it needs first, if any.
    case yourBrowser
    /// Sites to pin, the theme colour, where the address bar goes, and what came over.
    case makeItYours

    public static func < (a: OnboardingStep, b: OnboardingStep) -> Bool { a.rawValue < b.rawValue }

    public var title: String {
        switch self {
        case .welcome: return "Welcome"
        case .basics: return "Basics"
        case .yourBrowser: return "Your browser"
        case .makeItYours: return "Make it yours"
        }
    }

    /// What VoiceOver reads on the bar: "Step 2 of 4, Basics".
    public var progressLabel: String { "Step \(rawValue + 1) of \(Self.allCases.count), \(title)" }

    /// The share of the bar filled while this step is up.
    public var progress: Double { Double(rawValue + 1) / Double(Self.allCases.count) }
}

/// The import window's screens. A first launch shows them under the four onboarding steps; Import from Arc or Dia… starts at
/// `source` and ends after `credentialsResult`.
public enum ImportStep: Int, CaseIterable, Comparable, Sendable {
    case cover, basics
    case source, safariExport, passwordsFile, unlock, spaces, extensions, progress, credentialsResult
    case pinnedTabs, personalization

    public static func < (a: ImportStep, b: ImportStep) -> Bool { a.rawValue < b.rawValue }

    /// The onboarding step a first launch shows this screen under. Nil for the screens only Import from Arc or Dia… shows
    /// (picking spaces and extensions, the progress tiles, the passwords' result): a first launch brings over everything the
    /// browser has, behind Make it yours, and says there how it went.
    public var onboardingStep: OnboardingStep? {
        switch self {
        case .cover: return .welcome
        case .basics: return .basics
        case .source, .safariExport, .passwordsFile, .unlock: return .yourBrowser
        case .pinnedTabs, .personalization: return .makeItYours
        case .spaces, .extensions, .progress, .credentialsResult: return nil
        }
    }
}

/// Which screen comes next where the first launch and Import from Arc or Dia… part ways.
public enum OnboardingFlow {
    /// After the cover, always the basics: they hold the ad blocker as well as the default browser, so a Mac where
    /// OpenBrowser already opens links still sees them.
    public static let afterCover = ImportStep.basics

    public static let afterBasics = ImportStep.source

    /// Once the import has started: a first launch goes on to Make it yours while it runs; Import from Arc or Dia… shows
    /// its progress tiles.
    public static func afterImportStarts(firstRun: Bool, offersPinnedTabs: Bool) -> ImportStep {
        firstRun ? makeItYours(offersPinnedTabs: offersPinnedTabs) : .progress
    }

    /// Make it yours starts with sites to pin while the favorites grid has room, then the theme and layout.
    public static func makeItYours(offersPinnedTabs: Bool) -> ImportStep { offersPinnedTabs ? .pinnedTabs : .personalization }
}

/// How the onboarding moves between screens: a 0.35 s slide, a cross-fade of the same length with Reduce Motion on.
public enum OnboardingMotion {
    public enum Kind: String, Sendable, Equatable { case slide, crossFade }

    public static let duration = 0.35

    /// How far a screen travels as it slides in or out, in points.
    public static let slideDistance = 48.0

    public static func kind(reduceMotion: Bool) -> Kind { reduceMotion ? .crossFade : .slide }
}

/// The basics step's words. Its one ad blocker row turns on both of OpenBrowser's built-in lists
/// (AppSettings.blockAdsAndTrackers); Settings ▸ Privacy names them and turns them on one by one.
public enum OnboardingBasics {
    public static let title = "Start with the basics"
    public static let blockAdsTitle = "Block ads and trackers"
    /// Dia's DisclosureView adBlockerRow.
    public static let blockAdsCaption = "You won’t see them. And they won’t see you."
}

/// What Make it yours says about the import running behind it.
public enum OnboardingImportSummary {
    public enum State: Equatable, Sendable {
        /// Nothing was picked to bring over.
        case none
        case running
        /// `parts`: what came over, counted ("2 spaces", "34 tabs"); `failed`: a sentence for each part that didn't.
        case done(parts: [String], failed: [String])
    }

    /// Why Start browsing relaunches OpenBrowser first, as the progress step said before: Chromium loads extensions,
    /// and the passwords and sign-ins staged for it, only at start-up.
    public enum Restart: Sendable { case none, extensions, credentials }

    public struct Button: Equatable, Sendable {
        public let title: String
        public let enabled: Bool
        public init(title: String, enabled: Bool) {
            self.title = title
            self.enabled = enabled
        }
    }

    public static func title(_ state: State, source: String) -> String? {
        switch state {
        case .none: return nil
        case .running: return "Bringing over your \(source) data…"
        case .done(let parts, let failed):
            if !failed.isEmpty { return "Some of your \(source) data didn’t come over" }
            return parts.isEmpty ? "\(source) had nothing to bring over" : "Your \(source) data is here"
        }
    }

    public static func detail(_ state: State) -> String? {
        switch state {
        case .none: return nil
        case .running: return "It keeps going while you choose."
        case .done(let parts, let failed):
            if !failed.isEmpty {
                return failed.map { $0.hasSuffix(".") ? $0 : $0 + "." }.joined(separator: " ") + " Import from Arc or Dia… can try again."
            }
            return parts.isEmpty ? nil : listed(parts) + "."
        }
    }

    /// Title and detail as the one line Make it yours shows: "Your Arc data is here: 2 spaces and 34 tabs.", and once
    /// the import is done, why Start browsing restarts OpenBrowser.
    public static func line(_ state: State, source: String, restart: Restart = .none) -> String? {
        guard let title = title(state, source: source) else { return nil }
        guard case .done(_, let failed) = state else { return detail(state).map { title + " " + $0 } ?? title }
        let text = detail(state).map { title + (failed.isEmpty ? ": " : ". ") + $0 } ?? title
        switch restart {
        case .none: return text
        case .extensions: return text + (text.hasSuffix(".") ? " " : ". ") + "OpenBrowser restarts once to load the extensions."
        case .credentials: return text + (text.hasSuffix(".") ? " " : ". ") + "OpenBrowser restarts once to bring in the passwords."
        }
    }

    /// The last screen's button waits for the import: it may need a relaunch once it ends.
    public static func button(_ state: State) -> Button {
        state == .running ? Button(title: "Importing…", enabled: false) : Button(title: "Start browsing", enabled: true)
    }

    /// "A", "A and B", "A, B and C".
    public static func listed(_ parts: [String]) -> String {
        guard parts.count > 1 else { return parts.first ?? "" }
        return parts.dropLast().joined(separator: ", ") + " and " + parts[parts.count - 1]
    }
}
