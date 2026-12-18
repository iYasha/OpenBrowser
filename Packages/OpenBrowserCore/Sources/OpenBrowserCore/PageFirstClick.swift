/// Whether the click that brings OpenBrowser forward from behind another app also reaches the page under it (AppKit's
/// `acceptsFirstMouse`, asked of the page's view when its window isn't key).
///
/// Arc's doesn't: measured on Arc 1.174.3 (30 Nov 2026) with Finder in front, one click on a link in an Arc page
/// brought Arc forward and the page heard nothing (no pointerdown, mousedown, mouseup or click, no navigation); the
/// next click opened the link. OpenBrowser's page view said yes, because Chromium's does while a DevTools session is attached,
/// and every OpenBrowser page has one: a click meant to bring OpenBrowser forward pressed a link or a button (#947).
///
/// macOS makes OpenBrowser active before AppKit hands it that click, so "is OpenBrowser active" alone can't tell it apart: the click
/// that brought OpenBrowser forward is the one made no later than the moment OpenBrowser became active (`activatedAt`, both on the
/// system's uptime clock, as NSEvent.timestamp is). Inside OpenBrowser (another OpenBrowser window in front, or the sidebar focused
/// and the page in its docked window) Chromium's own answer stands, so a click on the page right after one on the
/// sidebar still reaches it.
public enum PageFirstClick {
    /// A click this soon after OpenBrowser became active still counts as the one that brought it forward: the window server
    /// stamps the click, then activates OpenBrowser, and AppKit hands the click over after.
    public static let activationSlack = 0.05

    /// Whether a click is the one that brought OpenBrowser forward from behind another app: OpenBrowser isn't active yet, or the click
    /// was made no later than the moment it became active. A sidebar row ignores it, as Arc's do (#1015): measured on
    /// Arc 1.17x (offline copy, real clicks, 30 Nov 2026) with Finder in front, a click on a sidebar tab brought Arc
    /// forward and left the open tab as it was, 6 times out of 6; the next click switched.
    public static func broughtOpenBrowserForward(openbrowserIsActive: Bool, clickedAt: Double, activatedAt: Double?) -> Bool {
        guard openbrowserIsActive else { return true }
        if let activatedAt, clickedAt <= activatedAt + activationSlack { return true }
        return false
    }

    /// Settings ▸ Tabs ▸ "Switch tabs from behind other apps" (`AppSettings.switchTabsFromBehind`, #1015), OpenBrowser's own and
    /// off by default: the click on a sidebar row that brings OpenBrowser forward opens the row too. A row that doesn't take the
    /// first mouse only hears that click when macOS made OpenBrowser active before handing it over, so on, the row takes it.
    public static func sidebarRowTakesFirstMouse(switchFromBehind: Bool) -> Bool {
        sidebarRowTakesFirstMouse(switchFromBehind: switchFromBehind, broughtOpenBrowserForward: true)
    }

    /// Whether a sidebar row or favorite takes the click on a browser window that isn't key. A click inside OpenBrowser, while a
    /// Peek, a Little Window or another of its windows has the keys, is an ordinary one and opens the row, as in Arc,
    /// where the rows stay in reach of a Peek (#242). Answering no to it, the first click only made the window key
    /// (#1124). The click that brings OpenBrowser forward takes it only with "Switch tabs from behind other apps" on (#1015).
    public static func sidebarRowTakesFirstMouse(switchFromBehind: Bool, broughtOpenBrowserForward: Bool) -> Bool {
        switchFromBehind || !broughtOpenBrowserForward
    }

    /// Whether a sidebar row acts on a click: always while OpenBrowser was already in front; the click that brought it forward
    /// only with "Switch tabs from behind other apps" on (#1015), otherwise only Arc's coming forward.
    public static func sidebarRowTakesClick(broughtOpenBrowserForward: Bool, switchFromBehind: Bool) -> Bool {
        !broughtOpenBrowserForward || switchFromBehind
    }

    /// A click on the floating sidebar (the sidebar slid out over a hidden one) while another app is in front (#1070). Its
    /// panel never makes OpenBrowser active on its own, so that click switched the tab and left the other app in front, with the
    /// setting off and on. It goes as on the docked sidebar: OpenBrowser comes forward, and the row opens only with "Switch tabs
    /// from behind other apps" on. With OpenBrowser in front it is an ordinary click.
    public static func floatingSidebarClick(openbrowserIsActive: Bool, switchFromBehind: Bool) -> (bringsOpenBrowserForward: Bool, rowTakesClick: Bool) {
        openbrowserIsActive ? (false, true) : (true, switchFromBehind)
    }

    /// `clickedAt`: the click's time (nil when asked without an event). `activatedAt`: when OpenBrowser last became active.
    public static func reachesPage(openbrowserIsActive: Bool, clickedAt: Double?, activatedAt: Double?, chromiumAnswer: Bool) -> Bool {
        guard openbrowserIsActive else { return false }
        if let clickedAt, let activatedAt, clickedAt <= activatedAt + activationSlack { return false }
        return chromiumAnswer
    }
}
