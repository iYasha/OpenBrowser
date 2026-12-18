import OpenBrowserCore
import Testing

/// The permission prompt's question for each kind of request. One prompt asks everywhere (the popover from the site
/// controls and the card over a page without them): "Allow <host> to …?", the host set in bold.
struct PermissionPromptTests {
    let site = "https://www.messenger.com/"

    @Test func notificationsAskToShowNotifications() {
        #expect(PermissionPrompt.question(origin: site, kinds: 8) == "Allow www.messenger.com to show notifications?")
    }

    @Test func devicesAreAccessed() {
        #expect(PermissionPrompt.question(origin: site, kinds: 1 | 2) == "Allow www.messenger.com to access your camera, microphone?")
        #expect(PermissionPrompt.question(origin: site, kinds: 4) == "Allow www.messenger.com to access your location?")
        #expect(PermissionPrompt.question(origin: site, kinds: 1 | 2 | 4) == "Allow www.messenger.com to access your camera, microphone, location?")
    }

    @Test func devicesAndNotificationsTogether() {
        #expect(PermissionPrompt.question(origin: site, kinds: 1 | 8) == "Allow www.messenger.com to access your camera and show notifications?")
    }

    // #137: Calendar's sheet said "is asking for a browser permission" for a type OpenBrowserCEF
    // didn't map. Every type OpenBrowserCEF maps is named, in the one question every prompt asks.
    @Test(Upstream.issue(137)) func chromesOtherTypesAreNamed() {
        let calendar = "https://calendar.google.com/"
        #expect(PermissionPrompt.question(origin: calendar, kinds: 1 << 18) == "Allow calendar.google.com to open a kind of link, like email or calendar links?")
        #expect(PermissionPrompt.question(origin: calendar, kinds: 1 << 7) == "Allow calendar.google.com to access other devices on your local network?")
        #expect(PermissionPrompt.question(origin: calendar, kinds: 1 << 6) == "Allow calendar.google.com to manage windows on all your displays?")
        #expect(PermissionPrompt.question(origin: calendar, kinds: 1 << 5 | 8 | 2) == "Allow calendar.google.com to access your microphone, show notifications and see text and images copied to the clipboard?")
        for request in PermissionPrompt.requests {
            #expect(!PermissionPrompt.question(origin: calendar, kinds: request.kind).contains("browser permission"))
        }
    }

    @Test(Upstream.issue(137)) func eachTypeHasItsOwnBit() {
        let bits = PermissionPrompt.requests.map(\.kind)
        #expect(Set(bits).count == bits.count)
        #expect(bits.allSatisfy { $0.nonzeroBitCount == 1 && $0 & (1 | 2 | 4 | 16) == 0 })
    }

    @Test func anythingElseIsAGenericPermission() {
        #expect(PermissionPrompt.question(origin: site, kinds: 16) == "Allow www.messenger.com to use a browser permission?")
        #expect(PermissionPrompt.question(origin: site, kinds: 0) == "Allow www.messenger.com to use a browser permission?")
        #expect(PermissionPrompt.question(origin: site, kinds: 8 | 16) == "Allow www.messenger.com to show notifications and use another browser permission?")
    }

    /// The popover from the site controls asks Arc's question: "Allow <host> to access your camera, microphone?".
    @Test(Upstream.issue(943))
    func thePopoverAsksArcsQuestion() {
        #expect(PermissionPrompt.question(origin: "https://meet.google.com/", kinds: 1 | 2)
                == "Allow meet.google.com to access your camera, microphone?")
        #expect(PermissionPrompt.question(origin: "https://maps.example", kinds: 4) == "Allow maps.example to access your location?")
        #expect(PermissionPrompt.question(origin: "http://127.0.0.1:47127/", kinds: 1 << 13)
                == "Allow 127.0.0.1:47127 to control and reprogram your MIDI devices?")
        #expect(PermissionPrompt.question(origin: "https://chat.example/", kinds: 2 | 8)
                == "Allow chat.example to access your microphone and show notifications?")
        #expect(PermissionPrompt.question(origin: "https://odd.example/", kinds: 16) == "Allow odd.example to use a browser permission?")
        #expect(PermissionPrompt.symbol(kinds: 1 | 2) == "camera.fill")
        #expect(PermissionPrompt.symbol(kinds: 2) == "mic.fill")
        #expect(PermissionPrompt.symbol(kinds: 1 << 13) == "pianokeys")
        #expect(PermissionPrompt.symbol(kinds: 1 << 26) == "hand.raised.fill")
    }

    /// Who is asking is the bold part of the question: the host right after "Allow ", with its port, never a
    /// word of the request that happens to spell the same (a host named "network" asking for the local network).
    @Test func theSiteIsTheBoldPart() {
        func bold(_ origin: String, _ kinds: UInt) -> String? {
            let question = PermissionPrompt.question(origin: origin, kinds: kinds)
            return PermissionPrompt.siteRange(in: question, origin: origin).map { String(question[$0]) }
        }
        #expect(bold("https://meet.google.com/", 1 | 2) == "meet.google.com")
        #expect(bold("http://127.0.0.1:47127/", 1 << 13) == "127.0.0.1:47127")
        #expect(bold("http://network/", 1 << 7) == "network")
        let local = PermissionPrompt.question(origin: "http://network/", kinds: 1 << 7)
        #expect(PermissionPrompt.siteRange(in: local, origin: "http://network/")?.lowerBound == local.index(local.startIndex, offsetBy: 6))
        // A sentence that isn't the site's question has no bold part.
        #expect(PermissionPrompt.siteRange(in: "Something else entirely", origin: "https://meet.google.com/") == nil)
        #expect(PermissionPrompt.siteRange(in: "Allow other.example to show notifications?", origin: "https://meet.google.com/") == nil)
    }
}
