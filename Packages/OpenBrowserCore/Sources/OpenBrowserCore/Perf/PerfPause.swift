import Foundation

/// When the recorder's samples, its blackbox writes and the main loop's watchdog rest: nobody can see OpenBrowser then, and
/// they would keep the Mac's processor from its deepest sleep.
public enum PerfPause {
    /// `active`: OpenBrowser is in front. `onScreen`: one of its windows is in sight. `displaysAsleep`: every display is off,
    /// where OpenBrowser stays in front all night on a Mac kept awake.
    public static func pauses(active: Bool, onScreen: Bool, displaysAsleep: Bool) -> Bool {
        displaysAsleep || (!active && !onScreen)
    }
}
