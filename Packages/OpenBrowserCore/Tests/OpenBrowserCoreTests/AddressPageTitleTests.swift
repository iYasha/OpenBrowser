import Foundation
import OpenBrowserCore
import Testing

@Suite struct AddressPageTitleTests {
    private let url = "https://github.com/iYasha/openbrowser/commits/main/"

    @Test func settingDefaultsOnAndRemembersTurningItOff() throws {
        #expect(AppSettings().showPageTitlesInAddressBar)
        var settings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(settings.showPageTitlesInAddressBar)
        #expect(SettingsIndex.entries.contains { $0.title == "Show page titles in the address bar" && $0.page == .addressBar })
        settings.showPageTitlesInAddressBar = false
        let saved = try JSONEncoder().encode(settings)
        let restored = try JSONDecoder().decode(AppSettings.self, from: saved)
        #expect(!restored.showPageTitlesInAddressBar)
        let item = SidebarItem.tab(url, title: "Commits", parent: nil)
        #expect(AddressPageTitle.suffix(for: item, host: "github.com", settings: restored).isEmpty)
        #expect(AddressPageTitle.suffix("Peek", url: url, host: "github.com", settings: restored).isEmpty)
    }

    @Test func pageTitleFollowsTheExistingAddress() {
        var tab = SidebarItem.tab(url, title: "  Commits  ·\n iYasha/openbrowser\u{202E}  ", parent: nil)
        tab.title = "Custom tab name"
        let suffix = AddressPageTitle.suffix(for: tab, host: "github.com", settings: AppSettings())
        #expect(suffix == " / Commits · iYasha/openbrowser")
        tab.notePageTitle("github.com", errorPage: true, pinned: false)
        #expect(AddressPageTitle.suffix(for: tab, host: "github.com", settings: AppSettings()).isEmpty)
    }

    @Test func noSeparatorWithoutADistinctWebPageTitle() {
        for fallback in ["", "  \n", "GitHub.com", "www.github.com", url] {
            #expect(AddressPageTitle.suffix(fallback, url: url, host: "github.com", settings: AppSettings()).isEmpty)
        }
        #expect(AddressPageTitle.suffix("Settings", url: "chrome://settings/", host: "settings", settings: AppSettings()).isEmpty)
    }

    /// Chromium names a page after its address until its title comes, without the http:// or a bare trailing slash.
    @Test func anAddressIsNoTitle() {
        func suffix(_ title: String, _ url: String) -> String {
            AddressPageTitle.suffix(title, url: url, host: "127.0.0.1", settings: AppSettings())
        }
        #expect(suffix("127.0.0.1:8000/page.html?n=one", "http://127.0.0.1:8000/page.html?n=one").isEmpty)
        #expect(suffix("https://127.0.0.1/a", "https://127.0.0.1/a").isEmpty)
        #expect(suffix("127.0.0.1:8000", "http://127.0.0.1:8000/").isEmpty)
        #expect(suffix("127.0.0.1:8000/other", "http://127.0.0.1:8000/page.html") == " / 127.0.0.1:8000/other")
    }

    @Test func longTitlesYieldToTheAddressAndButtons() {
        #expect(AddressPageTitle.fitsTitle(width: 30, remaining: 32))
        #expect(AddressPageTitle.fitsTitle(width: 250, remaining: 80))
        #expect(!AddressPageTitle.fitsTitle(width: 250, remaining: 20))
        #expect(!AddressPageTitle.fitsTitle(width: 0, remaining: 120))
    }
}
