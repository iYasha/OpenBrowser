import Foundation
import OpenBrowserCore
import Testing

/// The toast's entrance, exit and what VoiceOver hears (UI audit D3).
struct ToastMotionTests {
    /// It drops 8 pt into place as it fades in over 0.2 s and fades out over 0.15 s; with Reduce motion on it only fades,
    /// 0.12 s each way, and another message doesn't bump it.
    @Test func theToastSettlesInAndFadesOutAndOnlyFadesWithReduceMotion() {
        let table: [(reduce: Bool, drop: Double, entrance: Double, exit: Double, bumps: Bool)] = [
            (false, 8, 0.2, 0.15, true),
            (true, 0, 0.12, 0.12, false),
        ]
        for row in table {
            let e = ToastMotion.entrance(reduceMotion: row.reduce)
            #expect(e.drop == row.drop, "reduce=\(row.reduce)")
            #expect(e.duration == row.entrance, "reduce=\(row.reduce)")
            #expect(ToastMotion.exit(reduceMotion: row.reduce) == row.exit, "reduce=\(row.reduce)")
            #expect(ToastMotion.bumps(reduceMotion: row.reduce) == row.bumps, "reduce=\(row.reduce)")
        }
    }

    /// Every button the toast shows is a VoiceOver action, in the order they show.
    @Test func everyButtonIsAnAction() {
        #expect(ToastMotion.actions(action: "Share", second: nil, accessory: nil, opens: false, closes: false) == ["Share"])
        #expect(ToastMotion.actions(action: "Once", second: "Always", accessory: nil, opens: false, closes: true)
            == ["Once", "Always", "Close"])
        #expect(ToastMotion.actions(action: nil, second: nil, accessory: "Edit the shortcut", opens: false, closes: false)
            == ["Edit the shortcut"])
        #expect(ToastMotion.actions(action: nil, second: nil, accessory: nil, opens: true, closes: false) == ["Open"])
        #expect(ToastMotion.actions(action: nil, second: nil, accessory: nil, opens: false, closes: false).isEmpty)
    }

    /// VoiceOver hears the toast's words and what it can do, as one sentence each.
    @Test func theAnnouncementSaysTheWordsThenTheActions() {
        #expect(ToastMotion.announcement("Copied Current URL", actions: ["Share"])
            == "Copied Current URL. Actions available: Share.")
        #expect(ToastMotion.announcement("Allow pop-ups?", actions: ["Once", "Always", "Close"])
            == "Allow pop-ups? Actions available: Once, Always, Close.")
        #expect(ToastMotion.announcement("Copied Current URL", actions: []) == "Copied Current URL")
        let words = ToastMotion.words("You can use", keyCap: (keys: "⌘S", after: "to easily show and hide your Sidebar!"))
        #expect(words == "You can use ⌘S to easily show and hide your Sidebar!")
        // A toast that starts with its cap ("[⎋] again to exit fullscreen").
        #expect(ToastMotion.words("", keyCap: (keys: "⎋", after: "again to exit fullscreen")) == "⎋ again to exit fullscreen")
        #expect(ToastMotion.words("Copied Current URL", keyCap: nil) == "Copied Current URL")
    }
}
