import Testing
@testable import OpenBrowserCore

struct DeveloperBarAddressTests {
    @Test func hidesOnlyTheWebRootSlash() {
        #expect(DeveloperBarAddress.displayURL("https://www.tesla.com/") == "https://www.tesla.com")
        #expect(DeveloperBarAddress.displayURL("http://localhost:8080/") == "http://localhost:8080")
        for url in ["https://example.com", "https://example.com/docs/", "https://example.com//",
                    "https://example.com/%2F/", "https://example.com/?q=/", "https://example.com/#/",
                    "file:///tmp/", "openbrowser://settings/"] {
            #expect(DeveloperBarAddress.displayURL(url) == url)
        }
    }

    /// Arc's developer bar (@giladgd, #942): a lock over https, its red crossed-out lock over http off this Mac, and the
    /// "i" only for this Mac's own addresses.
    @Test(Upstream.issue(1731))
    func glyphByURL() {
        #expect(DeveloperBarAddress.glyph(url: "https://github.com/iYasha/openbrowser") == .lock)
        #expect(DeveloperBarAddress.glyph(url: "http://ee.eeee.ee/") == .insecure)
        #expect(DeveloperBarAddress.glyph(url: "http://watch.example:8080/page.html") == .insecure)
        for local in ["http://localhost:3000/", "http://127.0.0.1:8080/page.html", "http://127.4.5.6/", "http://[::1]:5173/",
                      "http://app.localhost/", "http://LOCALHOST./"] {
            #expect(DeveloperBarAddress.glyph(url: local) == .info, "\(local)")
        }
        #expect(DeveloperBarAddress.glyph(url: "file:///Users/me/index.html") == .info)
        #expect(DeveloperBarAddress.glyph(url: "http://127.0.0.1.example.com/") == .insecure, "not an address, a name")
        #expect(DeveloperBarAddress.glyph(url: "http://128.0.0.1/") == .insecure)
        #expect(DeveloperBarAddress.Glyph.insecure.symbol == "lock.slash.fill")
        #expect(DeveloperBarAddress.Glyph.lock.symbol == "lock.fill")
        #expect(DeveloperBarAddress.Glyph.info.symbol == "info")
    }

    /// Arc's sizes from the same pixel-aligned captures: a 14 pt lock in a 28 pt hover box, the URL in Inconsolata Medium at 13 pt, no tooltip.
    @Test(Upstream.issue(1731))
    func arcsSizes() {
        #expect(DeveloperBarAddress.glyphPointSize == 14)
        #expect(DeveloperBarAddress.glyphHoverBox == 28)
        #expect(DeveloperBarAddress.urlFontSize == 13)
        #expect(!DeveloperBarAddress.showsURLTooltip)
        let red = DeveloperBarAddress.insecureRed
        #expect([red.r, red.g, red.b].map { Int(($0 * 255).rounded()) } == [211, 97, 77])
    }
}

/// "Not secure" is drawn one way wherever it shows: Arc's red crossed-out lock in the developer bar's red, sized for its
/// place. It was drawn four ways: the sidebar's field and the developer bar had the red crossed-out lock, the Little
/// Window an orange open padlock, the Site Control Center's footer an open padlock in its text colour.
struct NotSecureMarkTests {
    typealias M = NotSecureMark

    @Test
    func oneGlyphInOneRedEverywhere() {
        for place in M.Place.allCases {
            #expect(M.symbol(place) == "lock.slash.fill", "\(place)")
            #expect(M.symbol(place) == DeveloperBarAddress.Glyph.insecure.symbol, "\(place)")
            #expect(M.red(place) == DeveloperBarAddress.insecureRed, "\(place)")
        }
        #expect(SidebarAddressField.lockSymbol == M.symbol(.sidebarField))
    }

    /// Sized for its place: the sidebar's 10 pt where the magnifier sits (#1737), the developer bar's 14 pt (#1731), 12 pt
    /// in the Little Window's pill and the Site Control Center's footer.
    @Test
    func sizedForItsPlace() {
        #expect(M.pointSize(.sidebarField) == 10)
        #expect(M.pointSize(.developerBar) == 14)
        #expect(M.pointSize(.littleWindow) == 12)
        #expect(M.pointSize(.siteControlCenter) == 12)
    }

    /// A click on it leads to the explanation, the Site Control Center, wherever the window has one: the sidebar's field
    /// (Arc's does nothing; Ivan's call, changing #1737) as the developer bar's glyph does (#944). The Little Window has no
    /// Site Control Center (Little Arc has none) and its pill opens the command bar; in the Site Control Center's own
    /// footer it shows the certificate.
    @Test
    func aClickLeadsToTheSiteControlCenter() {
        #expect(M.opensSiteControlCenter(.sidebarField))
        #expect(M.opensSiteControlCenter(.developerBar))
        #expect(!M.opensSiteControlCenter(.littleWindow))
        #expect(!M.opensSiteControlCenter(.siteControlCenter))
    }
}
