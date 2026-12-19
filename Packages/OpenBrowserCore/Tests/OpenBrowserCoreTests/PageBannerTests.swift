import Foundation
import OpenBrowserCore
import Testing

/// One page banner for what an agent did to a page, in plain words (UI audit D4).
struct PageBannerTests {
    /// The handoff banner says what happened and what to do, not a log line.
    @Test func theHandoffBannerSaysWhatHappenedAndWhatToDo() {
        #expect(PageBanner.handoffText(agent: "Claude") == "Claude used this page. Avoid entering passwords.")
        #expect(PageBanner.handoffButton(agent: "Claude") == "Return to Claude")
        #expect(!PageBanner.handoffText(agent: "Claude").contains("isolated"))
    }

    /// Pause (or Resume), then Stop: the macOS word, where the strip said Abort.
    @Test func theHeaderBannerPausesAndStops() {
        #expect(PageBanner.headerButtons(paused: false) == ["Pause", "Stop"])
        #expect(PageBanner.headerButtons(paused: true) == ["Resume", "Stop"])
        #expect(PageBanner.closeTitle == "Hide")
        #expect(PageBanner.height == 32 && PageBanner.rim == 4)
    }

    /// Both appearances have their own tones, and the text reads on the strip in each: dark ink on a light strip, light
    /// ink on a dark one. The handoff strip was one dark brown whatever the Mac's appearance.
    @Test func everyStateHasALightAndADarkLookThatReads() {
        func luminance(_ c: RGB) -> Double {
            func lin(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)
        }
        func contrast(_ a: RGB, _ b: RGB) -> Double {
            let (l1, l2) = (luminance(a), luminance(b))
            return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
        }
        for state in [PageBanner.State.active, .paused, .conflict] {
            let light = PageBanner.tones(state, dark: false), dark = PageBanner.tones(state, dark: true)
            #expect(light != dark, "\(state)")
            #expect(luminance(light.background.rgb) > luminance(light.ink.rgb), "\(state): dark ink on a light strip")
            #expect(luminance(dark.background.rgb) < luminance(dark.ink.rgb), "\(state): light ink on a dark strip")
            // WCAG AA for 12 pt text.
            #expect(contrast(light.background.rgb, light.ink.rgb) >= 4.5, "\(state) light")
            #expect(contrast(dark.background.rgb, dark.ink.rgb) >= 4.5, "\(state) dark")
            #expect(light.secondary.rgb == light.ink.rgb && light.secondary.alpha < 1)
            // The ✕ is the ink at its alpha over the strip: 3:1 at least, as a control's glyph.
            for t in [light, dark] {
                let a = t.secondary.alpha, bg = t.background.rgb, ink = t.secondary.rgb
                let x = RGB(a * ink.r + (1 - a) * bg.r, a * ink.g + (1 - a) * bg.g, a * ink.b + (1 - a) * bg.b)
                #expect(contrast(bg, x) >= 3, "\(state): the ✕ reads")
            }
        }
        // Amber for an agent's work, red only where the page's own headers won.
        let amber = PageBanner.tones(.active, dark: false).rim.rgb, red = PageBanner.tones(.conflict, dark: false).rim.rgb
        #expect(amber.r > amber.b && amber.g > amber.b && amber.g > 0.4)
        #expect(red.r > 0.7 && red.g < 0.3)
    }

    /// The header banner's line names the agent in plain words; the header names stay in its tooltip.
    @Test func theHeaderBannerNamesTheAgentInPlainWords() {
        let s = BrowserHeaders.BannerSummary(ruleCount: 1, agentName: "Claude", headerNames: ["X-Foo", "Y-Bar"],
                                             hasConflict: false, conflictSummary: nil, detailLines: ["[r1] *: X-Foo=1"])
        #expect(s.bannerText(for: .full) == "Headers changed by Claude")
        #expect(s.bannerToolTip.contains("X-Foo=1"))
        let paused = BrowserHeaders.BannerSummary(ruleCount: 1, agentName: "Claude", headerNames: ["X-Foo"], isPaused: true,
                                                  hasConflict: false, conflictSummary: nil, detailLines: [])
        #expect(paused.bannerText(for: .full) == "Header changes by Claude paused")
        let conflict = BrowserHeaders.BannerSummary(ruleCount: 1, agentName: "Claude", headerNames: ["X-Foo"],
                                                    hasConflict: true, conflictSummary: "X-Foo was overridden/blocked", detailLines: [])
        #expect(conflict.bannerText(for: .full) == "Headers changed by Claude, but X-Foo was overridden/blocked")
    }
}
