import OpenBrowserCore
import Foundation
import Testing

/// The Boost editor's title menu (#2320, item 28): what it offers on a new Boost, after an edit, after a reset.
struct BoostMenuTests {
    @Test(Upstream.issue(2320)) func aNewBoostOffersOnlyShuffleUntilItsFirstEdit() {
        var b = Boost(host: "example.com")
        #expect(BoostMenu.actions(for: b, isNew: true) == .init(rename: false, reset: false, delete: false))
        b.hue = 0.4
        #expect(BoostMenu.actions(for: b, isNew: true) == .init(rename: true, reset: true, delete: true))
    }

    @Test(Upstream.issue(2320)) func resetTurnsOffOnlyResetOnASavedBoost() {
        let saved = Boost(host: "example.com", name: "Reading")
        #expect(BoostMenu.actions(for: saved, isNew: false) == .init(rename: true, reset: false, delete: true))
        var edited = saved
        edited.textCase = .upper
        #expect(BoostMenu.actions(for: edited, isNew: false).reset)
    }

    @Test(Upstream.issue(2320)) func renamingOrSwitchingOffIsNotAnEditToReset() {
        var b = Boost(host: "example.com", name: "Renamed")
        b.enabled = false
        #expect(!BoostMenu.actions(for: b, isNew: false).reset)
    }
}
