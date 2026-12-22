import OpenBrowserCore
import Foundation
import Testing

/// One casing rule per kind of text (UI audit F3, Dec 2026): Title Case for toasts, menu items, buttons and
/// tooltips; sentence case for Settings rows, headers, body text and alert titles; no "Enable", no colon, no "I",
/// no other browser in a Settings row; US spelling and the typographic apostrophe everywhere. The rules are
/// `Wording`'s; these tests hold the app's own strings to them. Arc's labels, kept word for word, are listed with
/// where Arc has them.
struct WordingTests {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    // MARK: The rules

    @Test func titleCase() {
        #expect(Wording.titleCaseProblems("Screenshot Copied to Clipboard").isEmpty)
        #expect(Wording.titleCaseProblems("Copied URL as Markdown").isEmpty)
        #expect(Wording.titleCaseProblems("Open in iCloud").isEmpty, "a name with a capital inside stays as it is")
        #expect(Wording.titleCaseProblems("Couldn’t Install \\(name)").isEmpty, "an interpolation is a name")
        #expect(Wording.titleCaseProblems("Download name reverted") == [.lowercaseWord("name"), .lowercaseWord("reverted")])
        #expect(Wording.titleCaseProblems("Things to") == [.lowercaseWord("to")], "the last word is capitalized")
    }

    @Test func sentenceCase() {
        #expect(Wording.sentenceCaseProblems("Show the Reader button").isEmpty, "Reader is a name")
        #expect(Wording.sentenceCaseProblems("Open a Little Window from anywhere.").isEmpty)
        #expect(Wording.sentenceCaseProblems("Syncs even with iCloud Drive off. Needs a restart.").isEmpty,
                "iCloud Drive is a name; a new sentence starts with a capital")
        #expect(Wording.sentenceCaseProblems("Use \\(home)’s “\\(e.name)” in \\(Self.joined(list))?").isEmpty,
                "interpolations read from source are names")
        #expect(Wording.sentenceCaseProblems("⇧⌘T and ⌘Z reopen it").isEmpty, "a key is a capital")
        #expect(Wording.sentenceCaseProblems("Show full URL").isEmpty, "an acronym stays")
        #expect(Wording.sentenceCaseProblems("“Open Link in New Tab” brings the tab forward.").isEmpty,
                "a quoted menu item keeps its Title Case")
        #expect(Wording.sentenceCaseProblems("Show Previews") == [.capitalizedWord("Previews")])
        #expect(Wording.sentenceCaseProblems("This Boost Link Doesn’t Work")
                == [.capitalizedWord("Link"), .capitalizedWord("Doesn’t"), .capitalizedWord("Work")])
    }

    @Test func toastsAreShort() {
        #expect(Wording.toastProblems("Copied Current URL").isEmpty)
        #expect(Wording.toastProblems("This Easel Is Too Big to Share") == [.tooLong(words: 7)])
    }

    @Test func settingsWords() {
        #expect(Wording.settingsProblems("Enable Max") == [.startsWithEnable])
        #expect(Wording.settingsProblems("Websites will use:") == [.trailingColon])
        #expect(Wording.settingsProblems("Open the window when I press it") == [.firstPerson])
        #expect(Wording.settingsProblems("An open folder sits on a card, as in Dia.") == [.namesAnotherBrowser("as in Dia")])
        #expect(Wording.settingsProblems("Up to 8 panes, not Arc’s four.") == [.namesAnotherBrowser("not Arc’s")])
        #expect(Wording.settingsProblems("Rebuild from Arc…").isEmpty, "naming Arc to import from it is fine")
    }

    @Test func spellingAndApostrophes() {
        #expect(Wording.sharedProblems("The player takes your space’s colour.") == [.britishSpelling("colour")])
        #expect(Wording.sharedProblems("Messages Isn't Available") == [.straightApostrophe])
        #expect(Wording.sharedProblems("Messages Isn’t Available").isEmpty)
    }

    // MARK: Settings

    /// Arc's Settings labels, word for word.
    private static let arcSettings: [String: String] = [
        "Your Data and Settings": "Arc's Settings ▸ Profiles header",
        "Reset Translated-site Prompts": "Arc's Settings ▸ Advanced button (TranslateReset), on Privacy ▸ Translation since UI/UX audit S1",
        "Enable Boosts on websites you visit": "Arc's Settings ▸ Boosts switch (docs/arc-parity.md)",
        "Enable Picture in Picture when you leave a video tab": "Arc's Settings ▸ Links switch",
        "Open Little Window when I press … in any app": "Arc's \"Open Little Arc when I press ⌥⌘N in any app\"",
        "Share Favorites across Spaces": "Arc's Settings ▸ Spaces \"Share Favorites across Spaces...\"",
        "Press Command + F on any page to ask a question and let Max answer it for you in seconds.": "Arc Max's own words",
        "Press the … icon to let your Sidebar organize itself whenever you have six or more Today Tabs.": "Arc Max's own words",
        "Have your tabs automatically renamed with tidier, shorter titles when you Pin them.": "Arc Max's own words",
        "Enable Max": "Arc Max's switch",
    ]

    /// Rows whose words other tests or scenarios find them by, and which keep "Space" until those change with them.
    private static let pinnedSettings: [String: String] = [
        "uBlock Origin": "The extension’s registered name",
        "Reopen tabs from this Space only": "ReopenClosedTabTests and reopen-closed-tab scenarios",
        "⌃Tab stays in the current Space": "tab-switcher scenarios",
        "Ring tabs the tab switcher brings from another Space": "tab-switcher-ring-option scenario",
        "Full-screen videos in their own Space": "fullscreen-video-own-space scenario",
        "⇧⌘T reopens tabs from the Space you’re in.": "Tabs & Links ▸ Behavior's detail lines",
        "⌃Tab lists recent tabs from this Space only.": "Tabs & Links ▸ Behavior's detail lines",
        "A tab ⌃Tab brings from another Space gets a ring.": "Tabs & Links ▸ Behavior's detail lines",
        "A full-screen video gets its own Space; the window stays put.": "Tabs & Links ▸ Behavior's detail lines",
    ]

    /// Every row, header and detail in Settings, as the search index has them (generated from the panes by
    /// scripts/settings-index.py): rows and headers in sentence case, and none of them says "Enable", ends in a
    /// colon, speaks as "I" or describes itself by another browser. Buttons are Title Case and only get the word rules.
    @Test func settingsFollowTheRules() {
        var bad: [String] = []
        for entry in SettingsIndex.entries {
            for text in [entry.section, entry.title, entry.detail] where !text.isEmpty {
                if Self.arcSettings[text] != nil || Self.pinnedSettings[text] != nil { continue }
                // A button (unmarked, or a title ending in "…" that opens something) is Title Case.
                let button = text == entry.title && (!entry.marked || text.hasSuffix("…"))
                let found = button
                    ? Wording.settingsWordProblems(text) + Wording.sharedProblems(text)
                    : Wording.settingsProblems(text)
                if !found.isEmpty {
                    bad.append("\(text.replacingOccurrences(of: "\\(", with: "{")): \(found.map(\.description).joined(separator: ", "))")
                }
            }
        }
        #expect(bad.isEmpty, "\(Set(bad).sorted().joined(separator: "\n"))")
    }

    // MARK: Toasts and alerts, read from the app's sources

    /// Arc's toasts, word for word.
    private static let arcToasts: [String: String] = [
        "Copied item links": "Arc's, lower case as in Arc",
        "Download name reverted!": "Arc's DownloadRenamedToastContentView (docs/arc-reverse-engineering.md)",
        "You can use": "Arc's \"You can use ⌘S to easily show and hide your Sidebar!\"",
        "OpenBrowser version copied to clipboard": "Arc's didCopyVersionToClipboard, \"Arc version copied to clipboard\"",
        "Verification code": "AutoFill's own name for the field (autofill-verification-code scenario)",
    ]

    /// Arc's alert titles, word for word, and ones locked by shipped-issue tests.
    private static let fixedAlerts: [String: String] = [
        "Rename your Profile": "DialogTests, locked",
        "Rename this Boost": "Arc's Boost editor (docs/arc-parity.md)",
        "Alt Text": "Arc's Easel alt text sheet (EaselCanvasTests)",
        "New Tab Header": "The command name in manual-tab-header (#2180)",
        "Install Page as App": "the command's name (scenarios)",
        "Kagi Private Session Link": "Kagi's name for it",
        "Downloads in progress": "DialogTests, locked",
        "Delete your “\\(space.title)” Space?": "Arc's (docs/arc-reverse-engineering.md), DialogTests",
        "Delete your \\(item.title ?? L10n.tr(\"Pull Requests\")) Live Folder?": "Arc's \"Delete your %@ Live Folder?\" (docs/live-folders.md)",
    ]

    /// Every toast with words written out in the app: Title Case, four words or fewer.
    @Test func toastsFollowTheRules() throws {
        let toasts = try Self.literals(called: #"\b(?:showToast|showCommandToast|showCaptureToast|toast)\((?:L10n\.tr\()?""#)
        #expect(toasts.count > 30, "found \(toasts.count) toasts")
        let bad = toasts.filter { Self.arcToasts[$0.text] == nil }.compactMap { t -> String? in
            let found = Wording.toastProblems(t.text)
            return found.isEmpty ? nil : "\(t.place) “\(t.shown)”: \(found.map(\.description).joined(separator: ", "))"
        }
        #expect(bad.isEmpty, "\(bad.joined(separator: "\n"))")
    }

    /// Every alert title written out in the app: sentence case, "couldn’t" and "can’t" as words (not "could not").
    @Test func alertTitlesFollowTheRules() throws {
        let titles = try Self.literals(called: #"(?:AppDialog\(title: |messageText = |\balert\()(?:L10n\.tr\()?""#)
        #expect(titles.count > 20, "found \(titles.count) alert titles")
        let bad = titles.filter { Self.fixedAlerts[$0.text] == nil }.compactMap { t -> String? in
            var found = Wording.sentenceCaseProblems(t.text).map(\.description)
            if t.text.range(of: #"\b(?:could|can|does) not\b|\bcannot\b"#, options: [.regularExpression, .caseInsensitive]) != nil {
                found.append("write couldn’t, can’t, doesn’t")
            }
            return found.isEmpty ? nil : "\(t.place) “\(t.shown)”: \(found.joined(separator: ", "))"
        }
        #expect(bad.isEmpty, "\(bad.joined(separator: "\n"))")
    }

    // MARK: Reading the sources

    private struct Literal {
        let place: String, text: String
        /// The text with its interpolations as {…}: Swift Testing drops an issue whose message has `\(` in it.
        var shown: String { text.replacingOccurrences(of: "\\(", with: "{") }
    }

    /// The string literal right after `call` (a pattern ending in its opening quote) in every Swift file of the app,
    /// with interpolations kept as written and literals that are only interpolations or empty left out.
    private static func literals(called call: String) throws -> [Literal] {
        let sources = root.appendingPathComponent("Sources/OpenBrowser")
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        let pattern = try NSRegularExpression(pattern: call + #"((?:[^"\\\n]|\\\((?:[^()"]|"[^"]*"|\([^()]*\))*\)|\\.)*)""#)
        var out: [Literal] = []
        for file in files {
            let lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
            for (i, line) in lines.enumerated() where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                let ns = line as NSString
                for m in pattern.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
                    let text = ns.substring(with: m.range(at: 1))
                    let words = text.replacingOccurrences(of: #"\\\((?:[^()"]|"[^"]*"|\([^()]*\))*\)"#, with: "",
                                                          options: .regularExpression)
                    guard words.rangeOfCharacter(from: .letters) != nil else { continue }
                    out.append(Literal(place: "\(file.lastPathComponent):\(i + 1)", text: text))
                }
            }
        }
        return out
    }
}
