import Foundation

/// How a toast comes and goes, and what VoiceOver hears of it (UI audit D3). The toast is the app's main confirmation
/// ("Copied Current URL", "Screenshot Copied to Clipboard", a verification code's AutoFill…), and it was drawn in layers of
/// a panel that VoiceOver never saw: someone using it got no confirmation at all, and couldn't reach its buttons.
///
/// Arc's toast springs in from 40 % of its size with a 4 % overshoot and shrinks back into its top in 80 ms (ShinyToast,
/// measured on Arc 1.171). OpenBrowser's drops a few points into place as it fades in, as macOS's own notification banners
/// arrive, and fades out where it stands: a deliberate departure from Arc for a calmer confirmation. With Reduce motion on
/// only the fades are left.
public enum ToastMotion {
    /// How the toast arrives: from `drop` points above its place, fading in, both over `duration` seconds, eased out.
    public struct Entrance: Equatable, Sendable {
        public let drop: Double
        public let duration: Double
    }

    public static func entrance(reduceMotion: Bool) -> Entrance {
        reduceMotion ? Entrance(drop: 0, duration: 0.12) : Entrance(drop: 8, duration: 0.2)
    }

    /// How long the toast takes to fade out, where it stands.
    public static func exit(reduceMotion: Bool) -> Double { reduceMotion ? 0.12 : 0.15 }

    /// Whether another message while the toast is up bumps it (Arc's 1 → 1.044 → 1): not with Reduce motion on.
    public static func bumps(reduceMotion: Bool) -> Bool { !reduceMotion }

    /// The toast's buttons as VoiceOver's actions, in the order they show: its button, the second one, the link under it,
    /// Open for a toast that is itself a button ("New Tab Created" opens its tab), Close for one with an ✕.
    public static func actions(action: String?, second: String?, accessory: String?, opens: Bool, closes: Bool) -> [String] {
        [action, second, accessory, opens ? "Open" : nil, closes ? "Close" : nil].compactMap { $0 }
    }

    /// The toast's words as one line: the text, then a key cap's keys and the words after it ("You can use ⌘S to easily
    /// show and hide your Sidebar!").
    public static func words(_ text: String, keyCap: (keys: String, after: String)?) -> String {
        guard let keyCap else { return text }
        return [text, keyCap.keys, keyCap.after].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// What VoiceOver says when the toast shows, once, at medium priority: its words, then the actions it offers.
    public static func announcement(_ words: String, actions: [String]) -> String {
        guard !actions.isEmpty else { return words }
        let sentence = words.last.map { ".!?…".contains($0) } == true ? words : words + "."
        return "\(sentence) Actions available: \(actions.joined(separator: ", "))."
    }
}
