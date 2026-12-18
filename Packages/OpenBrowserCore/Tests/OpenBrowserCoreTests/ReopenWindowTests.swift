import OpenBrowserCore
import Testing

/// OpenBrowser opened again while it runs (its Dock icon, Raycast, `open -an OpenBrowser`).
struct ReopenWindowTests {
    /// A Little Window was in front before switching away: macOS puts it back in front with the keyboard as OpenBrowser comes
    /// forward, and the reopen event keeps it in front instead of raising the browser window over it.
    @Test func theWindowWithTheKeyboardStaysInFront() {
        #expect(ReopenWindow.on(openbrowserWindowOnScreen: true, openbrowserWindowHasKeyboard: true) == .keyWindow)
    }

    /// A Raycast hotkey brought OpenBrowser forward (its menu bar showed) with none of its windows in front or holding the
    /// keyboard: the front one of OpenBrowser's windows comes forward, as before 1.0. It left the windows as they were.
    @Test(Upstream.issue(1789))
    func withNoWindowHoldingTheKeyboardTheFrontOneComesForward() {
        #expect(ReopenWindow.on(openbrowserWindowOnScreen: true, openbrowserWindowHasKeyboard: false) == .frontWindow)
    }

    /// Nothing of OpenBrowser's on screen (the last browser window closed, OpenBrowser in the menu bar, every window minimized): the
    /// browser window comes back, as before.
    @Test func withNothingOnScreenTheBrowserWindowComesBack() {
        #expect(ReopenWindow.on(openbrowserWindowOnScreen: false, openbrowserWindowHasKeyboard: false) == .browserWindow)
        #expect(ReopenWindow.on(openbrowserWindowOnScreen: false, openbrowserWindowHasKeyboard: true) == .browserWindow)
    }
}
