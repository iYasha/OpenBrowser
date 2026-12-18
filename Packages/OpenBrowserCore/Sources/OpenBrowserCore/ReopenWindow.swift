import Foundation

/// What OpenBrowser does when it is opened again while it runs: a click on its Dock icon, or a launcher (Raycast, Spotlight,
/// `open -an OpenBrowser`) starting it, both of which send the reopen event after bringing OpenBrowser forward. Coming forward, macOS
/// usually has the window used last in front already, a Little Window too, and OpenBrowser leaves the order alone: it raised the
/// browser window over a Little Window every time, and getting back to it took a window switch. But a launcher's hotkey
/// can bring OpenBrowser forward with no window of its own in front (#1789: OpenBrowser's menu bar showed, its window stayed behind the
/// other app's), so the window with the keyboard is still ordered front, or, when none has it, the front one of OpenBrowser's
/// windows on screen. The browser window comes back only when nothing of OpenBrowser's is on screen: macOS has nothing to bring
/// back when the last browser window was closed (OpenBrowser only hides it) or put away in the menu bar, or when every window
/// is minimized.
public enum ReopenWindow: Equatable {
    /// The browser window, Little Window or Settings window with the keyboard comes in front, its Space shown. It was
    /// the one in front already when macOS brought OpenBrowser forward, so nothing goes over a Little Window.
    case keyWindow
    /// None of OpenBrowser's windows has the keyboard: the front one of them on screen comes in front and takes it.
    case frontWindow
    /// The browser window in use, shown (brought back if it was closed or put away).
    case browserWindow

    /// `openbrowserWindowOnScreen`: a browser window, Little Window or Settings window is visible, not minimized and not faded
    /// out. Panels (command bars, menus, a Peek) and Picture in Picture don't count: nothing to come back to.
    /// `openbrowserWindowHasKeyboard`: one of those windows is the key window.
    public static func on(openbrowserWindowOnScreen: Bool, openbrowserWindowHasKeyboard: Bool) -> ReopenWindow {
        guard openbrowserWindowOnScreen else { return .browserWindow }
        return openbrowserWindowHasKeyboard ? .keyWindow : .frontWindow
    }
}
