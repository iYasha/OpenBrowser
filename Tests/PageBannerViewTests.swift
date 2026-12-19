import AppKit

/// The banners over a page an agent touched, read from views that are never shown (UI audit D4): one component in plain
/// words, borderless buttons, a ✕ that hides, Light and Dark tones, and the handoff banner's 4 pt rim.
@main
enum PageBannerViewTests {
    private static var checks = 0

    @MainActor
    static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        ReduceTransparency.shared.force(false)
        theHeaderBannerSaysWhoChangedTheHeadersAndStops()
        aNarrowPaneGetsGlyphButtons()
        theHandoffBannerHidesToARimAndComesBack()
        bothFollowTheAppearance()
        print("Page banner: \(checks) checks passed")
    }

    @MainActor
    private static func summary(paused: Bool = false, conflict: Bool = false) -> BrowserHeaders.BannerSummary {
        BrowserHeaders.BannerSummary(ruleCount: 1, agentName: "Claude", headerNames: ["X-Foo", "Y-Bar"], isPaused: paused,
                                     hasConflict: conflict, conflictSummary: conflict ? "X-Foo was overridden/blocked" : nil,
                                     detailLines: ["[r1] *: X-Foo=1, Y-Bar=2"])
    }

    /// "Headers changed by Claude" with Pause and Stop, then the ✕; each runs its own callback; no Aqua bezel buttons.
    @MainActor
    private static func theHeaderBannerSaysWhoChangedTheHeadersAndStops() {
        let banner = HeaderOverrideBannerView(frame: NSRect(x: 0, y: 0, width: 800, height: PageBannerView.height))
        banner.appearance = NSAppearance(named: .aqua)
        var calls: [String] = []
        banner.onTogglePause = { calls.append("pause") }
        banner.onAbort = { calls.append("stop") }
        banner.onDismiss = { calls.append("hide") }
        banner.configure(with: summary())
        banner.layoutSubtreeIfNeeded()
        expect(banner.displayedText == "Headers changed by Claude", "the line names the agent (\(banner.displayedText))")
        expect(banner.buttonTitles == ["Pause", "Stop"], "Pause, then Stop (\(banner.buttonTitles))")
        expect(banner.toolTip?.contains("X-Foo=1") == true, "the header names and rules are in its tooltip")
        expect(PageBannerView.height == 32, "32 pt tall")
        let buttons = banner.subviews.compactMap { $0 as? NSButton }
        expect(buttons.count == 3 && buttons.allSatisfy { !$0.isBordered && $0 is PageBannerButton },
               "three borderless buttons (Pause, Stop and the ✕), none an Aqua bezel")
        expect(banner.press("Pause") && banner.press("Stop") && banner.press("Hide") && calls == ["pause", "stop", "hide"],
               "each button runs its own: \(calls)")
        expect(!banner.press("Abort") && !banner.press("Dismiss"), "Abort and Dismiss are gone")
        let names = (banner.accessibilityCustomActions() ?? []).map(\.name)
        expect(names == ["Pause", "Stop", "Hide"], "VoiceOver has the same three (\(names))")
        expect(banner.debugState == "'Headers changed by Claude' buttons Pause, Stop, Hide light active", banner.debugState)
        banner.configure(with: summary(paused: true))
        banner.layoutSubtreeIfNeeded()
        expect(banner.buttonTitles == ["Resume", "Stop"] && banner.state == .paused, "paused, Pause turns into Resume")
        banner.configure(with: summary(conflict: true))
        expect(banner.state == .conflict && banner.displayedText.hasPrefix("Headers changed by Claude"), "a conflict keeps the plain line")
    }

    /// Below 260 pt the buttons become glyphs; their names stay what VoiceOver reads.
    @MainActor
    private static func aNarrowPaneGetsGlyphButtons() {
        let banner = HeaderOverrideBannerView(frame: NSRect(x: 0, y: 0, width: 240, height: PageBannerView.height))
        banner.configure(with: summary())
        banner.layoutSubtreeIfNeeded()
        let buttons = banner.subviews.compactMap { $0 as? PageBannerButton }
        expect(buttons.allSatisfy { $0.image != nil && $0.title.isEmpty }, "glyph buttons on a narrow pane")
        expect(banner.buttonTitles == ["Pause", "Stop"], "still named Pause and Stop")
        let label = banner.subviews.compactMap { $0 as? NSTextField }.first
        expect((label?.frame.maxX ?? .infinity) <= (buttons.map(\.frame.minX).min() ?? 0), "the text ends before the buttons")
    }

    /// "Claude used this page. Avoid entering passwords." with Return to Claude; Hide leaves a 4 pt rim of the banner's
    /// amber, which a click (or VoiceOver's Show) brings back.
    @MainActor
    private static func theHandoffBannerHidesToARimAndComesBack() {
        let host = NSView(frame: NSRect(x: 0, y: 0, width: 700, height: 400))
        let banner = LittleHandoffBannerView(agentName: "Claude", reason: "shared profile")
        host.appearance = NSAppearance(named: .aqua)
        host.addSubview(banner)
        banner.frame = NSRect(x: 0, y: 400 - banner.shownHeight, width: 700, height: banner.shownHeight)
        var returned = 0
        banner.onReturn = { returned += 1 }
        expect(banner.displayedText == "Claude used this page. Avoid entering passwords.", banner.displayedText)
        expect(banner.buttonTitles == ["Return to Claude"], "\(banner.buttonTitles)")
        expect(banner.toolTip?.contains("shared profile") == true, "the agent's reason is in the tooltip, not the line")
        expect(banner.press("Return to Claude") && returned == 1, "Return to Claude runs")
        expect(banner.shownHeight == 32, "shown, 32 pt")
        expect(banner.press("Hide") && banner.isCollapsed && banner.shownHeight == 4, "Hide leaves a 4 pt rim")
        let rim = banner.layer?.backgroundColor.flatMap { NSColor(cgColor: $0)?.usingColorSpace(.sRGB) }
        let amber = PageBanner.tones(.active, dark: false).rim.rgb
        expect(rim.map { abs($0.redComponent - amber.r) < 0.01 && abs($0.greenComponent - amber.g) < 0.01 && $0.alphaComponent == 1 } == true,
               "the rim is the banner's amber")
        expect(!banner.press("Return to Claude"), "hidden, its buttons are out of reach")
        expect((banner.accessibilityCustomActions() ?? []).map(\.name) == ["Show"], "VoiceOver can bring it back")
        expect(banner.press("rim") && !banner.isCollapsed && banner.shownHeight == 32, "a click on the rim brings it back")
    }

    /// Light ink on a dark strip in Dark, dark ink on a light one in Light, for both banners.
    @MainActor
    private static func bothFollowTheAppearance() {
        for dark in [false, true] {
            let look = NSAppearance(named: dark ? .darkAqua : .aqua)
            let header = HeaderOverrideBannerView(frame: NSRect(x: 0, y: 0, width: 800, height: 32))
            header.appearance = look
            header.configure(with: summary())
            let handoff = LittleHandoffBannerView(agentName: "Claude", reason: nil)
            handoff.appearance = look
            handoff.applyColors()
            let tones = PageBanner.tones(.active, dark: dark)
            for banner in [header as PageBannerView, handoff] {
                let bg = banner.layer?.backgroundColor.flatMap { NSColor(cgColor: $0)?.usingColorSpace(.sRGB) }
                expect(bg.map { abs($0.redComponent - tones.background.rgb.r) < 0.01 && abs($0.blueComponent - tones.background.rgb.b) < 0.01 } == true,
                       "\(type(of: banner)) takes the \(dark ? "dark" : "light") strip")
                expect(banner.debugState.hasSuffix("\(dark ? "dark" : "light") active"), banner.debugState)
            }
        }
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else { fatalError(message) }
        checks += 1
    }
}
