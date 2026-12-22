import OpenBrowserCore
import Testing

struct QuickActionScriptTests {
    @Test(Upstream.issue(2181), arguments: [
        "", "example.com", "https://", "https://bad host/path", "http:///path",
        "https://example.com:99999", "https://user:password@example.com",
        "javascript:alert(1)", "data:text/html,test", "file:///test", "openbrowser://settings",
        "https://example.com/\n", " https://example.com",
    ])
    func invalidResultsDoNotBecomeNavigation(_ url: String) {
        #expect(QuickActions.validURL(url) == nil)
    }

    @Test(Upstream.issue(2181), arguments: ["https://example.com/path?q=a%20b#hash", "http://localhost:3000/api", "https://github.com/team/app/pull/123"])
    func webAddressesStayIntact(_ url: String) {
        #expect(QuickActions.validURL(url) == url)
    }
}
