import XCTest

/// `openbrowser://` links opened from outside the app.
final class LaunchLinkTests: BrowserTestCase {
    // promise: #1242
    /// A `openbrowser://voice` link from outside (here iOS itself, which like Safari or Messages names no
    /// source app) brings the search sheet up without starting the microphone. With no source it
    /// counted as OpenBrowser's own widget, and voice search started listening.
    func testAVoiceLinkFromOutsideOnlyOpensSearch() {
        // The fake voice stands in for the microphone, so a voice search that starts shows its
        // overlay at once rather than asking for access.
        launch(["-OpenBrowserOpenURL", Self.page("First"), "-OpenBrowserSearch", "NO", "-OpenBrowserFakeVoice", "hello"])
        waitForPage("First")
        XCUIDevice.shared.system.open(URL(string: "openbrowser://voice")!)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCTAssertTrue(app.textFields["search-field"].waitForExistence(timeout: 10), "the search sheet comes up")
        sleep(2)
        keep("after openbrowser://voice from outside")
        XCTAssertFalse(app.descendants(matching: .any)["voice-overlay"].exists, "voice search didn't start")
    }

    // promise: #2119
    /// A link another app launches OpenBrowser with ("open in default browser") opens to its page. The search sheet came up
    /// over it, as on a plain launch, with Auto-Open Keyboard on (the default).
    func testALinkFromAnotherAppOpensToItsPage() {
        launch(["-OpenBrowserOpenLink", Self.page("Linked")])
        waitForPage("Linked")
        sleep(2)
        keep("launched with a link")
        XCTAssertFalse(app.textFields["search-field"].exists, "the search sheet stays down over the linked page")
    }
}
