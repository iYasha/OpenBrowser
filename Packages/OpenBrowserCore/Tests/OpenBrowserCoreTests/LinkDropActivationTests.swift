import OpenBrowserCore
import Testing

/// A link dragged from another app onto an OpenBrowser window brings OpenBrowser forward in the cases Arc does (#1332): a drop that opens
/// a new tab in a window with no page does, a drop a page takes doesn't. OpenBrowser 0.1.67 had both the other way round.
struct LinkDropActivationTests {
    @Test(Upstream.issue(1332))
    func fromAnotherAppAsArc() {
        #expect(LinkDropActivation.bringsOpenBrowserForward(.emptyWindow, openbrowserIsActive: false))
        #expect(!LinkDropActivation.bringsOpenBrowserForward(.page, openbrowserIsActive: false))
        #expect(!LinkDropActivation.bringsOpenBrowserForward(.split, openbrowserIsActive: false))
        #expect(LinkDropActivation.refusesActivationWhilePageTakesIt(openbrowserIsActive: false))
    }

    /// A drag inside OpenBrowser (a link from one window's page to another's) leaves OpenBrowser in front: nothing is refused.
    @Test(Upstream.issue(1332), arguments: [LinkDropActivation.Target.emptyWindow, .page, .split])
    func insideOpenBrowserNothingChanges(_ target: LinkDropActivation.Target) {
        #expect(LinkDropActivation.bringsOpenBrowserForward(target, openbrowserIsActive: true))
        #expect(!LinkDropActivation.refusesActivationWhilePageTakesIt(openbrowserIsActive: true))
    }
}
