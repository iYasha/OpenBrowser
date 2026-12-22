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

    /// Every window of OpenBrowser's minimized and a click on the Dock icon: the window minimized last comes back, as in Arc and
    /// every Mac app. OpenBrowser brings it back itself: AppKit would only if nothing else of OpenBrowser's were ordered in, and Chrome's
    /// windows that hold pages stay ordered in, unseen (#2069: once an installed site's window had opened, Chrome's own
    /// app delegate had taken the reopen from OpenBrowser's and the window stayed in the Dock).
    @Test(Upstream.issue(2069))
    func withNothingOnScreenTheMinimizedWindowComesBack() {
        #expect(ReopenWindow.on(openbrowserWindowOnScreen: false, openbrowserWindowHasKeyboard: false, openbrowserWindowMinimized: true) == .minimizedWindow)
        // Something of OpenBrowser's on screen: that one comes in front, and the minimized windows stay in the Dock.
        #expect(ReopenWindow.on(openbrowserWindowOnScreen: true, openbrowserWindowHasKeyboard: false, openbrowserWindowMinimized: true) == .frontWindow)
        #expect(ReopenWindow.on(openbrowserWindowOnScreen: true, openbrowserWindowHasKeyboard: true, openbrowserWindowMinimized: true) == .keyWindow)
        // Nothing minimized either (the last window closed, OpenBrowser in the menu bar): the browser window, as before.
        #expect(ReopenWindow.on(openbrowserWindowOnScreen: false, openbrowserWindowHasKeyboard: false, openbrowserWindowMinimized: false) == .browserWindow)
    }

    /// What counts as one of OpenBrowser's windows on screen: shown, not minimized, not faded out. Chrome's window that holds a
    /// profile's pages is ordered in at alpha 0 and is never seen, so it doesn't; nor is a minimized window.
    @Test(Upstream.issue(2069))
    func onlyAShownWindowCountsAsOnScreen() {
        #expect(ReopenWindow.countsOnScreen(visible: true, minimized: false, alpha: 1))
        #expect(!ReopenWindow.countsOnScreen(visible: true, minimized: false, alpha: 0))
        #expect(!ReopenWindow.countsOnScreen(visible: false, minimized: true, alpha: 1))
        #expect(!ReopenWindow.countsOnScreen(visible: false, minimized: false, alpha: 1))
    }
}
