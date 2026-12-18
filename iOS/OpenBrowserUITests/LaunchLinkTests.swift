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
}
