import Testing
@testable import OpenBrowserCore

struct TooltipGateTests {
    /// @giladgd's screenshots (#942): a screen capture tool came over OpenBrowser while the pointer rested on a button, and the
    /// tip showed over the capture anyway; Arc's didn't.
    @Test(Upstream.issue(1732))
    func noTipWhenAnotherWindowIsOverTheControlOrFocusWent() {
        #expect(TooltipGate.mayShow(pointerOnControl: true, ownWindowFrontmost: true, activeWhenWaitBegan: true, activeNow: true))
        #expect(!TooltipGate.mayShow(pointerOnControl: true, ownWindowFrontmost: false, activeWhenWaitBegan: true, activeNow: true),
                "another window is over the control at the pointer")
        #expect(!TooltipGate.mayShow(pointerOnControl: true, ownWindowFrontmost: true, activeWhenWaitBegan: true, activeNow: false),
                "OpenBrowser lost the focus during the wait")
        #expect(!TooltipGate.mayShow(pointerOnControl: false, ownWindowFrontmost: true, activeWhenWaitBegan: true, activeNow: true),
                "the pointer left the control")
        #expect(TooltipGate.mayShow(pointerOnControl: true, ownWindowFrontmost: true, activeWhenWaitBegan: false, activeNow: false),
                "a window of OpenBrowser in the background still shows its tips, as before")
    }
}
