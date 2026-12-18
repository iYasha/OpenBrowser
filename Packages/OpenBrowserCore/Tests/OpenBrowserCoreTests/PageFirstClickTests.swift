import OpenBrowserCore
import Testing

struct PageFirstClickTests {
    /// The click that brings OpenBrowser forward from behind another app only does that, as Arc's does: the page hears nothing.
    /// macOS makes OpenBrowser active before the click arrives, so it's the click made no later than that moment.
    @Test(Upstream.issue(947)) func theClickThatBringsOpenBrowserForwardOnlyDoesThat() {
        #expect(!PageFirstClick.reachesPage(openbrowserIsActive: true, clickedAt: 100.00, activatedAt: 100.01, chromiumAnswer: true))
        #expect(!PageFirstClick.reachesPage(openbrowserIsActive: true, clickedAt: 100.03, activatedAt: 100.00, chromiumAnswer: true))
        #expect(!PageFirstClick.reachesPage(openbrowserIsActive: false, clickedAt: nil, activatedAt: nil, chromiumAnswer: true))
    }

    /// Inside OpenBrowser, Chromium's own answer stands: a click on the page right after the sidebar still reaches it.
    @Test(Upstream.issue(947)) func insideOpenBrowserChromiumDecides() {
        #expect(PageFirstClick.reachesPage(openbrowserIsActive: true, clickedAt: 105, activatedAt: 100, chromiumAnswer: true))
        #expect(PageFirstClick.reachesPage(openbrowserIsActive: true, clickedAt: 105, activatedAt: nil, chromiumAnswer: true))
        #expect(!PageFirstClick.reachesPage(openbrowserIsActive: true, clickedAt: 105, activatedAt: 100, chromiumAnswer: false))
    }

    /// A sidebar tab clicked while another app is in front: Arc 1.17x (offline copy, real clicks, 30 Nov 2026, Finder in
    /// front) only came forward, 6 clicks out of 6, and switched on the next click. OpenBrowser switched on most such clicks
    /// and not on others, as macOS made OpenBrowser active before or after handing the click over (#1015).
    @Test(Upstream.issue(1015)) func aSidebarRowIgnoresTheClickThatBroughtOpenBrowserForward() {
        #expect(PageFirstClick.broughtOpenBrowserForward(openbrowserIsActive: false, clickedAt: 100, activatedAt: nil), "still in the background")
        #expect(PageFirstClick.broughtOpenBrowserForward(openbrowserIsActive: true, clickedAt: 100.00, activatedAt: 100.01), "activated by it")
        #expect(PageFirstClick.broughtOpenBrowserForward(openbrowserIsActive: true, clickedAt: 100.03, activatedAt: 100.00), "within the slack")
        #expect(!PageFirstClick.broughtOpenBrowserForward(openbrowserIsActive: true, clickedAt: 105, activatedAt: 100), "the next click switches")
        #expect(!PageFirstClick.broughtOpenBrowserForward(openbrowserIsActive: true, clickedAt: 105, activatedAt: nil))
    }

    /// Settings ▸ Tabs ▸ "Switch tabs from behind other apps" (#1015, OpenBrowser's own, off by default): the reporter wanted the
    /// click that brings OpenBrowser forward to open the tab too, every time. On, a row takes that click whether macOS made OpenBrowser
    /// active before or after handing it over (the row takes the first mouse, so it is handed over either way); off,
    /// Arc's rule above stands.
    @Test(Upstream.issue(1015)) func switchingFromBehindIsASettingThatTakesEveryClick() {
        #expect(!PageFirstClick.sidebarRowTakesFirstMouse(switchFromBehind: false), "off: Arc's, the click only brings OpenBrowser forward")
        #expect(PageFirstClick.sidebarRowTakesFirstMouse(switchFromBehind: true), "on: handed over even before OpenBrowser is active")
        #expect(!PageFirstClick.sidebarRowTakesClick(broughtOpenBrowserForward: true, switchFromBehind: false))
        #expect(PageFirstClick.sidebarRowTakesClick(broughtOpenBrowserForward: true, switchFromBehind: true))
        #expect(PageFirstClick.sidebarRowTakesClick(broughtOpenBrowserForward: false, switchFromBehind: false), "OpenBrowser in front: every click switches")
        #expect(PageFirstClick.sidebarRowTakesClick(broughtOpenBrowserForward: false, switchFromBehind: true))
        #expect(!AppSettings().switchTabsFromBehind, "off by default, as Arc")
    }

    /// A click on a sidebar row or favorite while a Peek (or another of OpenBrowser's windows) has the keys: the browser window
    /// isn't key, so AppKit asks the row whether it takes that click. It's an ordinary click inside OpenBrowser and opens the row,
    /// as in Arc, where the rows stay in reach of a Peek (#242). Since #1015 the row said no and the first click only made
    /// the window key (#1124). The click that brings OpenBrowser forward still only does that unless the setting is on.
    @Test(Upstream.issue(1124)) func aClickFromAPeekOpensTheRowFirstTime() {
        #expect(PageFirstClick.sidebarRowTakesFirstMouse(switchFromBehind: false, broughtOpenBrowserForward: false), "a Peek has the keys")
        #expect(PageFirstClick.sidebarRowTakesFirstMouse(switchFromBehind: true, broughtOpenBrowserForward: false))
        #expect(!PageFirstClick.sidebarRowTakesFirstMouse(switchFromBehind: false, broughtOpenBrowserForward: true), "Arc's, from behind")
        #expect(PageFirstClick.sidebarRowTakesFirstMouse(switchFromBehind: true, broughtOpenBrowserForward: true))
        #expect(!PageFirstClick.broughtOpenBrowserForward(openbrowserIsActive: true, clickedAt: 105, activatedAt: 100), "OpenBrowser in front, a Peek key")
    }

    /// The floating sidebar's click while another app is in front brings OpenBrowser forward and opens the row only with the
    /// setting on, as the docked sidebar's does; with OpenBrowser in front it is an ordinary click (#1070).
    @Test(Upstream.issue(1070)) func theFloatingSidebarGoesAsTheDockedOne() {
        #expect(PageFirstClick.floatingSidebarClick(openbrowserIsActive: false, switchFromBehind: false) == (true, false))
        #expect(PageFirstClick.floatingSidebarClick(openbrowserIsActive: false, switchFromBehind: true) == (true, true))
        #expect(PageFirstClick.floatingSidebarClick(openbrowserIsActive: true, switchFromBehind: false) == (false, true))
        #expect(PageFirstClick.floatingSidebarClick(openbrowserIsActive: true, switchFromBehind: true) == (false, true))
    }
}
