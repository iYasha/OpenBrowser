import OpenBrowserCore
import Foundation
import Testing

/// The first launch in four steps (Ivan, Dec 2026), where Dia's order ran to fourteen screens.
struct OnboardingTests {
    /// Four steps, named in plain words, each filling another quarter of the one bar.
    @Test func fourStepsUnderOneBar() {
        #expect(OnboardingStep.allCases.map(\.title) == ["Welcome", "Basics", "Your browser", "Make it yours"])
        #expect(OnboardingStep.basics.progressLabel == "Step 2 of 4, Basics")
        #expect(OnboardingStep.allCases.map(\.progress) == [0.25, 0.5, 0.75, 1])
    }

    /// Every screen a first launch shows sits under one of the four steps, in their order. Picking spaces and extensions,
    /// the progress tiles and the passwords' result are Import from Arc or Dia…'s alone.
    @Test func everyFirstLaunchScreenIsUnderOneOfTheFour() {
        let shown = ImportStep.allCases.compactMap(\.onboardingStep)
        #expect(Set(shown) == Set(OnboardingStep.allCases))
        #expect(shown == shown.sorted(), "the screens come in the steps' order")
        #expect(ImportStep.allCases.filter { $0.onboardingStep == nil } == [.spaces, .extensions, .progress, .credentialsResult])
        #expect([ImportStep.source, .safariExport, .passwordsFile, .unlock].allSatisfy { $0.onboardingStep == .yourBrowser },
                "a browser's exported file or password stays under Your browser")
        #expect([ImportStep.pinnedTabs, .personalization].allSatisfy { $0.onboardingStep == .makeItYours })
    }

    /// The cover leads to the basics even where OpenBrowser already opens links (the ad blocker is there too); the first
    /// launch never stops on the progress tiles, and Import from Arc or Dia… still does.
    @Test func whereTheFirstLaunchGoes() {
        #expect(OnboardingFlow.afterCover == .basics)
        #expect(OnboardingFlow.afterBasics == .source)
        #expect(OnboardingFlow.afterImportStarts(firstRun: true, offersPinnedTabs: true) == .pinnedTabs)
        #expect(OnboardingFlow.afterImportStarts(firstRun: true, offersPinnedTabs: false) == .personalization)
        #expect(OnboardingFlow.afterImportStarts(firstRun: false, offersPinnedTabs: true) == .progress)
        #expect(OnboardingFlow.makeItYours(offersPinnedTabs: false) == .personalization)
    }

    /// A 0.35 s slide between steps; a cross-fade of the same length with Reduce Motion on.
    @Test func slideOrCrossFade() {
        #expect(OnboardingMotion.duration == 0.35)
        #expect(OnboardingMotion.kind(reduceMotion: false) == .slide)
        #expect(OnboardingMotion.kind(reduceMotion: true) == .crossFade)
    }

    /// "Block ads and trackers" is one row for both built-in lists; their names stay in Settings ▸ Privacy.
    @Test func blockAdsAndTrackersTurnsBothLists() {
        var s = AppSettings()
        s.blockAdsAndTrackers = false
        #expect(!s.adAwayEnabled && !s.anudeepEnabled)
        s.blockAdsAndTrackers = true
        #expect(s.adAwayEnabled && s.anudeepEnabled)
        for words in [OnboardingBasics.blockAdsTitle, OnboardingBasics.blockAdsCaption] {
            #expect(!words.contains("AdAway") && !words.contains("Anudeep"))
        }
    }

    /// Make it yours says what the import behind it is doing, and holds Start browsing until it's done.
    @Test func theLastStepSumsUpTheImport() {
        typealias S = OnboardingImportSummary
        #expect(S.title(.none, source: "Arc") == nil && S.detail(.none) == nil)
        #expect(S.button(.none) == S.Button(title: "Start browsing", enabled: true))

        #expect(S.title(.running, source: "Arc") == "Bringing over your Arc data…")
        #expect(S.detail(.running) == "It keeps going while you choose.")
        #expect(S.button(.running) == S.Button(title: "Importing…", enabled: false))

        let done = S.State.done(parts: ["2 spaces", "34 tabs", "5 favorites"], failed: [])
        #expect(S.title(done, source: "Arc") == "Your Arc data is here")
        #expect(S.detail(done) == "2 spaces, 34 tabs and 5 favorites.")
        #expect(S.button(done) == S.Button(title: "Start browsing", enabled: true))

        let failed = S.State.done(parts: ["2 spaces"], failed: ["OpenBrowser could not save the imported passwords and cookies."])
        #expect(S.title(failed, source: "Chrome") == "Some of your Chrome data didn’t come over")
        #expect(S.detail(failed) == "OpenBrowser could not save the imported passwords and cookies. Import from Arc or Dia… can try again.")

        #expect(S.detail(.done(parts: [], failed: ["Extensions import failed for uBlock"]))
                == "Extensions import failed for uBlock. Import from Arc or Dia… can try again.")
        #expect(S.title(.done(parts: [], failed: []), source: "Safari") == "Safari had nothing to bring over")
        #expect(S.line(.none, source: "Arc") == nil)
        #expect(S.line(.running, source: "Arc") == "Bringing over your Arc data… It keeps going while you choose.")
        #expect(S.line(done, source: "Arc") == "Your Arc data is here: 2 spaces, 34 tabs and 5 favorites.")
        #expect(S.line(failed, source: "Chrome") == "Some of your Chrome data didn’t come over. OpenBrowser could not save the imported "
                + "passwords and cookies. Import from Arc or Dia… can try again.")
        #expect(S.line(.done(parts: [], failed: []), source: "Safari") == "Safari had nothing to bring over")
        // Start browsing relaunches for extensions or passwords (Chromium reads them at start-up), as the progress step said.
        #expect(S.line(done, source: "Arc", restart: .extensions)
                == "Your Arc data is here: 2 spaces, 34 tabs and 5 favorites. OpenBrowser restarts once to load the extensions.")
        #expect(S.line(.done(parts: [], failed: []), source: "Firefox", restart: .credentials)
                == "Firefox had nothing to bring over. OpenBrowser restarts once to bring in the passwords.")
        #expect(S.line(.running, source: "Arc", restart: .extensions) == "Bringing over your Arc data… It keeps going while you choose.")
        #expect(S.listed(["2 spaces"]) == "2 spaces" && S.listed(["a", "b"]) == "a and b")
    }
}
