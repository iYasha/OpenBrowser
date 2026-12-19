import Foundation
import OpenBrowserCore

/// How OpenBrowser writes the words it shows: one casing rule per kind of text, one ellipsis, one name per thing
/// (UI audit F3, Dec 2026). The app is US English and writes the typographic apostrophe.
///
/// - Toasts, menu items, buttons and tooltips are Title Case, Apple's title style: every word capitalized but
///   articles, coordinating conjunctions and prepositions of three letters or fewer. A toast says what happened in
///   four words or fewer, past tense where something was done ("Copied Current URL", "Page Saved").
/// - Settings rows, headers, body text and alert titles are sentence case: the first word capitalized, then only
///   names (`names`).
/// - A Settings row says what it does: it doesn't start with "Enable", end in a colon, speak as "I", or describe
///   itself by another browser ("as in Arc"). Arc's own labels, kept word for word, are the exceptions; the tests
///   list them.
enum Wording {
    enum Problem: Equatable, Sendable, CustomStringConvertible {
        /// Title Case wants this word capitalized.
        case lowercaseWord(String)
        /// Sentence case wants this word lowercase: it isn't a name.
        case capitalizedWord(String)
        /// A toast longer than `toastWordLimit` words.
        case tooLong(words: Int)
        /// A typewriter apostrophe (') where the typographic one (’) goes.
        case straightApostrophe
        /// A British spelling ("colour") where the app writes the US one.
        case britishSpelling(String)
        /// A switch that starts with "Enable": the row says what turns on.
        case startsWithEnable
        /// A label ending in a colon.
        case trailingColon
        /// "I" in a label: Settings speak to the person, not as them.
        case firstPerson
        /// Describes itself by another browser ("as in Dia", "like Arc’s Battery Saver").
        case namesAnotherBrowser(String)

        var description: String {
            switch self {
            case .lowercaseWord(let w): "“\(w)” should be capitalized (Title Case)"
            case .capitalizedWord(let w): "“\(w)” should be lowercase (sentence case)"
            case .tooLong(let n): "\(n) words; a toast has \(Wording.toastWordLimit) or fewer"
            case .straightApostrophe: "straight apostrophe; write ’"
            case .britishSpelling(let w): "“\(w)” is British spelling"
            case .startsWithEnable: "starts with “Enable”"
            case .trailingColon: "ends in a colon"
            case .firstPerson: "says “I”"
            case .namesAnotherBrowser(let s): "names another browser: “\(s)”"
            }
        }
    }

    /// A toast is a glance: four words or fewer ("Screenshot Copied to Clipboard").
    static let toastWordLimit = 4

    /// Words and phrases written capitalized inside a sentence: other apps and companies, the Mac's own names, and
    /// OpenBrowser's named features (Arc's, where Arc named them). Everything else is a common noun and lowercase:
    /// a space, a profile, a tab, a folder, the sidebar, the command bar. Words with a capital inside them
    /// (OpenBrowser, iCloud, DevTools), all-capital ones (URL, DNS) and single letters (⌘T, X) are names already
    /// and aren't listed.
    static let names: [String] = [
        // Other apps, sites, companies and lists.
        "Anudeep’s Blacklist", "Apple Intelligence", "Arc", "Chrome", "Chromium", "Dia", "Figma", "Gmail",
        "Google Calendar", "Google Mail", "Google", "Hacker News", "Kagi", "Linear", "Notion", "Safari",
        // The Mac's.
        "Clear", "Command", "Control", "Dock", "Finder", "iCloud Drive", "Liquid Glass", "Mac", "Markdown", "Messages",
        "Option", "Shift", "System Settings", "Tinted",
        // OpenBrowser's (and Arc's) features, and the buttons a row names.
        "5-Second Previews", "Ask on Page", "Boost", "Boosts", "Easel", "Easels", "Expand", "Favorite", "Favorites",
        "Library", "Little Window", "Little Windows", "Max", "New Tab", "Notify Me", "Peek", "Picture in Picture",
        InstantLinks.settingsTitle, ChatGPTCommandBar.settingsTitle, "Quick Actions", "Reader", "Semantic History Search", "Split View", "Tidy Downloads", "Tidy Group Names",
        "Tidy Tab Titles", "Tidy Tabs", "Today",
    ]

    /// Toasts: Title Case, `toastWordLimit` words or fewer, and the shared rules.
    static func toastProblems(_ text: String) -> [Problem] {
        var found = titleCaseProblems(text)
        let count = words(text).count
        if count > toastWordLimit { found.append(.tooLong(words: count)) }
        return found
    }

    /// Menu items, buttons, tooltips: Title Case and the shared rules.
    static func titleCaseProblems(_ text: String) -> [Problem] {
        var found = sharedProblems(text)
        let ws = words(text)
        for (i, w) in ws.enumerated() {
            guard let first = w.unicodeScalars.first, CharacterSet.lowercaseLetters.contains(first) else { continue }
            if hasInnerCapital(w) { continue }  // iCloud, macOS
            let edge = i == 0 || i == ws.count - 1
            if edge || !minorWords.contains(w.lowercased()) { found.append(.lowercaseWord(w)) }
        }
        return found
    }

    /// Settings rows and headers, body text, alert titles: sentence case and the shared rules.
    static func sentenceCaseProblems(_ text: String) -> [Problem] {
        var found = sharedProblems(text)
        for sentence in sentences(unquoted(interpolationsNamed(text))) {
            var rest = sentence
            for name in names.sorted(by: { $0.count > $1.count }) {
                rest = rest.replacingOccurrences(of: "(?<![\\w’])\(NSRegularExpression.escapedPattern(for: name))(?!\\w)",
                                                 with: "name", options: .regularExpression)
            }
            for w in words(rest).dropFirst() {
                guard let first = w.unicodeScalars.first, CharacterSet.uppercaseLetters.contains(first) else { continue }
                if hasInnerCapital(w) || w == w.uppercased() { continue }  // OpenBrowser, URL, ⌘T, I
                found.append(.capitalizedWord(w))
            }
        }
        return found
    }

    /// A Settings row's title or detail: sentence case, the shared rules, and what a row doesn't say.
    static func settingsProblems(_ text: String) -> [Problem] {
        sentenceCaseProblems(text) + settingsWordProblems(text)
    }

    /// What no Settings label says, whatever its casing (buttons and pickers too).
    static func settingsWordProblems(_ text: String) -> [Problem] {
        var found: [Problem] = []
        if text.hasPrefix("Enable ") { found.append(.startsWithEnable) }
        if text.hasSuffix(":") { found.append(.trailingColon) }
        if words(text).contains("I") { found.append(.firstPerson) }
        let browser = #"\b(?:(?:as in|like|unlike|not|than in) (?:Arc|Dia|Safari|Chrome|Firefox)\b(?:’s)?|(?:Arc|Dia)’s (?:short|four|Battery)\b)"#
        if let r = text.range(of: browser, options: .regularExpression) { found.append(.namesAnotherBrowser(String(text[r]))) }
        return found
    }

    /// Rules for every string the app shows.
    static func sharedProblems(_ text: String) -> [Problem] {
        var found: [Problem] = []
        if text.range(of: #"\p{L}'\p{L}|\p{L}'(?=\s|$)|^'|\s'\p{L}"#, options: .regularExpression) != nil {
            found.append(.straightApostrophe)
        }
        for w in words(text) where british[w.lowercased().replacingOccurrences(of: "’s", with: "")] != nil {
            found.append(.britishSpelling(w))
        }
        return found
    }

    // MARK: - Words

    /// Articles, coordinating conjunctions and prepositions of three letters or fewer: lowercase inside a title.
    static let minorWords: Set<String> = ["a", "an", "the", "and", "but", "or", "nor", "for", "so", "yet",
                                          "as", "at", "by", "in", "of", "on", "to", "up", "via", "per", "off", "vs"]

    /// British spellings the app has used, and the US word it writes.
    static let british: [String: String] = [
        "colour": "color", "colours": "colors", "coloured": "colored", "behaviour": "behavior",
        "favour": "favor", "favourite": "favorite", "favourites": "favorites", "grey": "gray", "centre": "center",
        "cancelled": "canceled", "organise": "organize", "organised": "organized",
    ]

    /// The words of `text`: runs of letters, digits and apostrophes, with ⌘-style keys, numbers and the ellipsis
    /// dropped. A Swift interpolation read from source (`\(name)`) counts as one word, a name ("XName").
    static func words(_ text: String) -> [String] {
        let stripped = interpolationsNamed(text)
        var out: [String] = []
        var current = ""
        func flush() {
            if let f = current.unicodeScalars.first, CharacterSet.letters.contains(f) { out.append(current) }
            current = ""
        }
        for ch in stripped {
            if ch.isLetter || ch.isNumber || ch == "’" || ch == "'" || (ch == "-" && !current.isEmpty) {
                current.append(ch)
            } else {
                flush()
            }
        }
        flush()
        return out.map { $0.hasSuffix("-") ? String($0.dropLast()) : $0 }
    }

    /// `text` with each Swift interpolation (`\(name)`, `\(a ?? "b")`) read from source written as the name "XName".
    static func interpolationsNamed(_ text: String) -> String {
        text.replacingOccurrences(of: #"\\\((?:[^()"]|"[^"]*"|\([^()]*\))*\)"#, with: " XName ", options: .regularExpression)
    }

    /// `text` with quoted names (“Open Link in New Tab”, a menu item named in a sentence) taken out.
    static func unquoted(_ text: String) -> String {
        text.replacingOccurrences(of: #"“[^”]*”|"[^"]*""#, with: "name", options: .regularExpression)
    }

    /// Sentences: a capital may start each one, after . ! ? ; : or a dash.
    static func sentences(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet(charactersIn: ".!?;:—"))
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// iCloud, macOS, OpenBrowser, DevTools: a capital after the first letter makes a word a name.
    static func hasInnerCapital(_ w: String) -> Bool {
        w.unicodeScalars.dropFirst().contains { CharacterSet.uppercaseLetters.contains($0) }
    }
}
