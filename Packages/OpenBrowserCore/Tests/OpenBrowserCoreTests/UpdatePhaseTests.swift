import OpenBrowserCore
import Testing

struct UpdatePhaseTests {
    @Test func aCheckCanBeCancelledAndRetriedAfterSparkleFinishes() {
        #expect(UpdatePhase.idle.action == .check)
        #expect(UpdatePhase.checking.action == .cancel)
        #expect(UpdatePhase.checking.status == "Checking for updates…")
        #expect(UpdatePhase.checking.afterDismissal == .idle)
        for result in [UpdatePhase.upToDate, .failed("Offline")] {
            #expect(result.afterDismissal == result)
            #expect(result.action == .check)
        }
    }

    @Test func updateDownloadsFirstAndRelaunchesOnlyWhenReady() {
        let release = UpdatePhase.Release(version: "1.2.3", build: "4")
        let offer = UpdatePhase.found(release, downloaded: false)
        #expect(offer.action == .update)
        #expect(offer.status == "OpenBrowser 1.2.3 is available.")
        #expect(offer.afterDismissal == .idle)
        #expect(UpdatePhase.downloading(received: 4, expected: 8).action == .cancel)
        #expect(UpdatePhase.extracting.action == nil)
        #expect(UpdatePhase.found(release, downloaded: true).action == .relaunch)
        #expect(UpdatePhase.readyToInstall.action == .relaunch)
        #expect(UpdatePhase.installing.action == nil)
    }
}
