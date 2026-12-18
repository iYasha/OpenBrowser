import OpenBrowserCore
import Testing

/// GitHub #581: a Little Window on a desktop is an ordinary panel, so picking it in Mission Control keeps OpenBrowser in front.
struct LittleWindowActivationTests {
    @Test(Upstream.issue(581)) func onADesktopItActivatesOpenBrowser() {
        #expect(LittleWindowActivation.space(types: [0]) == .desktop)
        #expect(!LittleWindowActivation.staysNonActivating(on: .desktop))
    }

    @Test(Upstream.issue(186)) func overAnotherAppsFullScreenItStaysNonActivating() {
        #expect(LittleWindowActivation.space(types: [4]) == .fullScreen)
        #expect(LittleWindowActivation.staysNonActivating(on: .fullScreen))
    }

    @Test func whenTheWindowServerDoesntSayItStaysAsItOpened() {
        #expect(LittleWindowActivation.space(types: []) == .unknown)
        #expect(LittleWindowActivation.space(types: [0, 0]) == .unknown)
        #expect(LittleWindowActivation.space(types: [2]) == .unknown)
        #expect(LittleWindowActivation.staysNonActivating(on: .unknown))
    }
}
