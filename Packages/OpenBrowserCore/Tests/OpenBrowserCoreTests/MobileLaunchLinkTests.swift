import OpenBrowserCore
import Testing

/// Which `openbrowser://` links may start the microphone (`MobileLaunchLink`).
struct MobileLaunchLinkTests {
    /// iOS gives no source for a link from another team's app, Safari and Messages included: that
    /// is outside, and `openbrowser://voice` from there only brings the search sheet up. Before, nil counted
    /// as OpenBrowser's own, and a link that launched OpenBrowser wasn't checked at all.
    @Test(Upstream.issue(1242))
    func aLinkFromAnotherAppDoesNotStartTheMicrophone() {
        #expect(!MobileLaunchLink.mayStartMicrophone(sourceApplication: nil))
        #expect(!MobileLaunchLink.mayStartMicrophone(sourceApplication: "com.apple.mobilesafari"))
        #expect(!MobileLaunchLink.mayStartMicrophone(sourceApplication: "io.github.iyasha.openbrowsernberry"))
    }

    @Test(Upstream.issue(1242))
    func openbrowsersOwnAppAndWidgetMayStartIt() {
        #expect(MobileLaunchLink.mayStartMicrophone(sourceApplication: "io.github.iyasha.openbrowser"))
        #expect(MobileLaunchLink.mayStartMicrophone(sourceApplication: "io.github.iyasha.openbrowser.OpenBrowserWidgets"))
    }
}
