import OpenBrowserCore
import Testing

struct SiteLinksTests {
    @Test func helpMenuUsesOpenBrowserDestinations() {
        let links = HelpMenuLinks.all
        #expect(links.map(\.title) == ["OpenBrowser Help", "Release Notes", "Report an Issue…", "Star OpenBrowser on GitHub"])
        #expect(links.map(\.url) == [SiteLinks.help, nil, SiteLinks.issues, SiteLinks.repository])
    }

    @Test func projectLinksAreDirect() {
        #expect(SiteLinks.repository == "https://github.com/iYasha/openbrowser")
        for url in [SiteLinks.help, SiteLinks.issues, SiteLinks.privacy, SiteLinks.protectedMedia,
                    SiteLinks.releases, ShareOpenBrowser.link] + UpdatedCardRow.allCases.map(\.url) {
            #expect(url.hasPrefix(SiteLinks.repository))
            #expect(!url.contains("utm_"))
        }
    }

    @Test func internalCommandsNeverComeFromImportedTabsOrPages() {
        for scheme in ["openbrowser", "openbrowser", "OPENBROWSER"] {
            #expect(!ImportedAddress.keeps(scheme + "://debug?quit=1"))
        }
    }
}
