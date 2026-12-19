import OpenBrowserCore
import Testing

/// Holding ⌘ or ⌥ in the command bar shows what Return does then on every row (UX audit K3).
struct CommandBarModifierVerbTests {
    private let browser = CommandBarModifierVerb.Host(background: true, split: true)

    /// Row kind × modifier, in a browser window that can do both.
    @Test func everyRowSaysWhatReturnDoesWithTheKeyHeld() {
        let table: [(CommandBarModifierVerb.Row, CommandBarModifierVerb.Held, String?)] = [
            (.openTab(sameSpace: true), .none, nil),
            // ⌘Return on an open tab opens its address again in a new background tab rather than switching (#85).
            (.openTab(sameSpace: true), .command, "Open Again in Background"),
            (.openTab(sameSpace: true), .option, "Open in Split View"),
            // A tab of another space can't join this one's Split View: ⌥Return switches to it, as Return does.
            (.openTab(sameSpace: false), .option, nil),
            (.openTab(sameSpace: false), .command, "Open Again in Background"),
            (.page, .none, nil),
            (.page, .command, "Open in Background"),
            (.page, .option, "Open in Split View"),
            (.search, .none, nil),
            (.search, .command, "Search in Background"),
            (.search, .option, "Search in Split View"),
            // A command runs as Return runs it, whatever is held.
            (.other, .command, nil),
            (.other, .option, nil),
        ]
        for (row, held, verb) in table {
            #expect(CommandBarModifierVerb.verb(for: row, held: held, host: browser) == verb, "\(row) with \(held)")
        }
    }

    /// A Little Window opens nothing in the background and has no Split View: its rows keep their words.
    @Test func aWindowThatCantDoItShowsNothing() {
        for row in [CommandBarModifierVerb.Row.openTab(sameSpace: true), .page, .search] {
            #expect(CommandBarModifierVerb.verb(for: row, held: .command, host: .none) == nil)
            #expect(CommandBarModifierVerb.verb(for: row, held: .option, host: .none) == nil)
        }
        // The empty New Tab has nothing to split with; the background still works.
        let newTab = CommandBarModifierVerb.Host(background: true, split: false)
        #expect(CommandBarModifierVerb.verb(for: .page, held: .option, host: newTab) == nil)
        #expect(CommandBarModifierVerb.verb(for: .page, held: .command, host: newTab) == "Open in Background")
    }

    /// ⌘ alone or ⌥ alone; ⇧⌘, ⌃⌥ and ⌘⌥ are other keys' (⇧ is Instant Links' Return).
    @Test func onlyOneOfTheTwoKeysAloneCounts() {
        #expect(CommandBarModifierVerb.held(command: true, option: false) == .command)
        #expect(CommandBarModifierVerb.held(command: false, option: true) == .option)
        #expect(CommandBarModifierVerb.held(command: false, option: false) == .none)
        #expect(CommandBarModifierVerb.held(command: true, option: true) == .none)
        #expect(CommandBarModifierVerb.held(command: true, option: false, shift: true) == .none)
        #expect(CommandBarModifierVerb.held(command: false, option: true, control: true) == .none)
    }

    @Test func theFooterNamesTheReturnsTheWindowCanDo() {
        #expect(CommandBarModifierVerb.hints(host: browser).map(\.label) == ["Open", "Background tab", "Split View"])
        #expect(CommandBarModifierVerb.hints(host: browser).map(\.keys) == [["↩"], ["⌘", "↩"], ["⌥", "↩"]])
        #expect(CommandBarModifierVerb.hints(host: .init(background: true, split: false)).map(\.label) == ["Open", "Background tab"])
    }

    /// Under the ⌘T bar's rows; not in Arc's compact panels (the sidebar's address panel, the developer bar's, the
    /// Little Window's card), not without rows, and not where no variant works.
    @Test func theFooterShowsOnlyUnderTheFullBarsRows() {
        #expect(CommandBarModifierVerb.showsFooter(rows: 3, compact: false, host: browser))
        #expect(!CommandBarModifierVerb.showsFooter(rows: 3, compact: true, host: browser))
        #expect(!CommandBarModifierVerb.showsFooter(rows: 0, compact: false, host: browser))
        #expect(!CommandBarModifierVerb.showsFooter(rows: 3, compact: false, host: .none))
    }
}
