import OpenBrowserCore
import Testing

/// UI/UX audit S4: Settings' content stays put between tabs. The four tabs with pages showed a 179 pt list and 556 pt
/// cards at x 244; the six without stretched their cards to 736 pt at x 64, so a click along the tabs moved the
/// content sideways and back.
struct SettingsColumnsTests {
    @Test func everyTabHasTheListAndArcsCardsInTheSamePlace() {
        for tab in SettingsTab.allCases where tab != .sync {
            let layout = SettingsColumns.layout(for: tab)
            #expect(layout.listWidth == 179, "\(tab)")
            #expect(layout.contentX == 244, "\(tab): the cards start where every other tab's do")
            #expect(layout.contentWidth == 556, "\(tab): Arc's card width")
        }
        #expect(SettingsColumns.windowWidth == 864)
        #expect(SettingsColumns.pageWidth == 684, "Arc's window, beside the list")
    }

    /// The first tab keeps the whole window, 34 pt in as Arc's Account tab: its rows beside the member card ran to two
    /// lines in Arc's page (settings-layout).
    @Test func theFirstTabKeepsTheWholeWindow() {
        let layout = SettingsColumns.layout(for: .sync)
        #expect(layout.listWidth == nil)
        #expect(layout.contentX == 34 && layout.contentWidth == 796)
        #expect(SettingsListRow.top(.sync).title == "Account", "never the name on the tab")
    }

    /// Arc's detail column beside its 340 pt shortcut list is 200 pt: two 64 pt keys fit, four shrink to fit.
    @Test func bigKeysFitBesideTheShortcutList() {
        #expect(SettingsColumns.keyCapSide(count: 2, width: 200) == 64)
        #expect(SettingsColumns.keyCapSide(count: 3, width: 200) == 62)
        #expect(SettingsColumns.keyCapSide(count: 4, width: 200) == 45)
        for n in 1...4 {
            let side = SettingsColumns.keyCapSide(count: n, width: 200)
            #expect(Double(n) * side + Double(n - 1) * 6 <= 200)
        }
    }

    /// Search's results keep the whole window, as before.
    @Test func searchTakesTheWholeWidth() {
        let layout = SettingsColumns.layout(for: .general, searching: true)
        #expect(layout.listWidth == nil)
        #expect(layout.contentX == 64)
        #expect(layout.contentWidth == 736)
    }

    @Test func aTabWithPagesListsItsPages() {
        #expect(SettingsSections.rows(for: .design, headers: ["Tabs", "Favorites"]) == SettingsTab.design.pages.map { .page($0) })
        #expect(SettingsSections.rows(for: .ai, headers: []) == [.page(.max), .page(.agents)])
    }

    /// A tab of one page lists its sections, by their headers in order, each once.
    @Test func aTabOfOnePageListsItsSections() {
        #expect(SettingsSections.rows(for: .general, headers: ["Address bar", "New tab opens", "Browsing", "When OpenBrowser opens"])
                == [.section("Address bar"), .section("New tab opens"), .section("Browsing"), .section("When OpenBrowser opens")])
        #expect(SettingsSections.rows(for: .extensions, headers: ["Shared", "Default", "Shared", "", "Popups"])
                == [.section("Shared"), .section("Default"), .section("Popups")])
    }

    /// The member card, the profiles and the shortcuts come before any header: the list starts with the tab, for the top.
    @Test func aPageThatOpensBeforeItsFirstHeaderStartsWithTheTab() {
        #expect(SettingsSections.rows(for: .sync, headers: ["Sync", "Your data"]) == [.top(.sync), .section("Sync"), .section("Your data")])
        #expect(SettingsSections.rows(for: .profiles, headers: ["Your Data and Settings"])
                == [.top(.profiles), .section("Your Data and Settings")])
    }

    /// Nowhere to jump to: the tab alone, so the column is never empty.
    @Test func aPageWithNoSectionsListsTheTabAlone() {
        #expect(SettingsSections.rows(for: .shortcuts, headers: []) == [.top(.shortcuts)])
        #expect(SettingsSections.rows(for: .privacy, headers: ["Data"]) == [.top(.privacy)])
    }

    private let general: [SettingsListRow] = [.section("Address bar"), .section("New tab opens"), .section("Browsing"), .section("When")]
    private func marks(_ ys: [Double]) -> [SettingsHeaderMark] {
        zip(["Address bar", "New tab opens", "Browsing", "When"], ys).map { SettingsHeaderMark(title: $0, y: $1) }
    }

    /// The section being read is the last whose header has passed a third of the way down.
    @Test func theSectionBeingReadIsTheLastPastAThirdOfTheWay() {
        #expect(SettingsSections.current(of: general, marks: marks([20, 260, 420, 600]), height: 561) == .section("Address bar"))
        #expect(SettingsSections.current(of: general, marks: marks([-300, 150, 300, 480]), height: 561) == .section("New tab opens"))
        #expect(SettingsSections.current(of: general, marks: marks([-700, -400, -100, 80]), height: 561) == .section("When"))
    }

    /// A short last section can't scroll to the top: clicked, it is the one lit while its header shows.
    @Test func theRowClickedStaysLitWhileItsHeaderShows() {
        let atEnd = marks([-500, -260, 40, 300])
        #expect(SettingsSections.current(of: general, marks: atEnd, height: 561) == .section("Browsing"))
        #expect(SettingsSections.current(of: general, marks: atEnd, height: 561, picked: .section("When")) == .section("When"))
        // Scrolled on past it, or back above it, the reading line decides again.
        #expect(SettingsSections.current(of: general, marks: marks([-900, -700, -500, -200]), height: 561, picked: .section("Browsing"))
                == .section("When"))
        #expect(SettingsSections.current(of: general, marks: marks([20, 260, 420, 600]), height: 561, picked: .section("When"))
                == .section("Address bar"))
    }

    /// Before the first header passes, a page that opens before it is at its top.
    @Test func atTheTopThePageIsAtItsTop() {
        let rows: [SettingsListRow] = [.top(.sync), .section("Sync"), .section("Your data")]
        let ys = [SettingsHeaderMark(title: "Sync", y: 300), SettingsHeaderMark(title: "Your data", y: 520)]
        #expect(SettingsSections.current(of: rows, marks: ys, height: 561) == .top(.sync))
        // The Account tab's first header sits beside the member card, past the reading line: at the top, the top.
        let beside = [SettingsHeaderMark(title: "Sync", y: 60), SettingsHeaderMark(title: "Your data", y: 420)]
        #expect(SettingsSections.current(of: rows, marks: beside, height: 561) == .section("Sync"))
        #expect(SettingsSections.current(of: rows, marks: beside, height: 561, atTop: true) == .top(.sync))
        #expect(SettingsSections.current(of: rows, marks: beside, height: 561, picked: .section("Your data"), atTop: true)
                == .section("Your data"), "a click still lights its row")
        #expect(SettingsSections.current(of: SettingsTab.design.pages.map { .page($0) }, marks: [], height: 561) == nil,
                "a tab with pages lights its page, not a section")
    }
}
