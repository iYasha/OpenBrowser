import Foundation
import Testing
@testable import OpenBrowserCore

/// One action, one wording (Ivan, Dec 2026): the onboarding, Settings' Account banner, General, the Home page's bar and
/// the OpenBrowser menu said "Set OpenBrowser as default browser", "Make OpenBrowser your default", "Make Default", "Set
/// OpenBrowser as Default" and "Set as Default Browser" for the same press.
struct DefaultBrowserWordingTests {
    /// Every button says Arc's menu row, and while macOS's own dialog is up every one says so instead.
    @Test func everyButtonSaysArcsMenuRowAndTheSameThingWhileMacOSAsks() {
        #expect(DefaultBrowserWording.action == "Set as Default Browser")
        #expect(DefaultBrowserWording.button(prompting: false) == "Set as Default Browser")
        #expect(DefaultBrowserWording.button(prompting: true) == "Confirm in the dialog…")
        // The Home page's bar (Dia's) asks with the same words as the rest.
        #expect(HomeDefaultBrowser.setLabel == DefaultBrowserWording.action)
        // The onboarding's checkbox: the same words, in a checkbox's sentence case.
        #expect(DefaultBrowserWording.checkbox == "Set as default browser")
        #expect(DefaultBrowserWording.checkbox.lowercased() == DefaultBrowserWording.action.lowercased())
    }

    /// The line beside a button says who opens links from other apps now, by the browser's name.
    @Test func theDetailNamesWhoOpensLinksFromOtherAppsNow() {
        #expect(DefaultBrowserWording.detail(isDefault: false, current: "Google Chrome") == "Links from other apps open in Google Chrome.")
        #expect(DefaultBrowserWording.detail(isDefault: false, current: nil) == "Links from other apps open in another browser.")
        #expect(DefaultBrowserWording.detail(isDefault: false, current: "  ") == "Links from other apps open in another browser.")
        #expect(DefaultBrowserWording.detail(isDefault: true, current: nil) == "Links from other apps open in OpenBrowser.")
        // Settings' Account banner keeps Arc's sentence.
        #expect(DefaultBrowserWording.notDefault == "OpenBrowser isn’t your default browser.")
    }
}
