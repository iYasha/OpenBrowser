import CraCore
import Foundation
import Testing

/// The "Cra updated!" card's rows: What's new, Report an Issue, and Star on GitHub until it's clicked.
struct UpdatedCardRowsTests {
    @Test func aFreshCardAsksForAStarAtTheBottom() {
        let rows = UpdatedCardRow.rows(AppSettings())
        #expect(rows == [.whatsNew, .issues, .star])
        #expect(rows.map(\.title) == ["What’s new", "Report an Issue", "Star on GitHub"])
        #expect(UpdatedCardRow.cardHeight(rows: rows.count) == 102 + 31.7)
    }

    /// Cra can't see who starred, so one click on the row is taken as the star and it stops asking.
    @Test func theStarRowGoesOnceClicked() {
        var s = AppSettings()
        s.answerStarRow()
        #expect(s.askedToStar)
        #expect(UpdatedCardRow.rows(s) == [.whatsNew, .issues])
        #expect(UpdatedCardRow.cardHeight(rows: 2) == 102, "Arc's two-row card")
    }

    @Test func eachRowOpensItsProjectLink() {
        #expect(UpdatedCardRow.whatsNew.url == "https://github.com/iYasha/openbrowser/releases")
        #expect(UpdatedCardRow.issues.url == "https://github.com/iYasha/openbrowser/issues")
        #expect(UpdatedCardRow.star.url == "https://github.com/iYasha/openbrowser")
    }

    /// Settings from before the row haven't clicked it; the click is saved and syncs to the
    /// person's other Macs (the star is theirs, not the Mac's), and never goes into a report.
    @Test func theClickIsSavedSyncedAndUnreported() throws {
        let old = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(!old.askedToStar)
        var s = AppSettings()
        s.answerStarRow()
        let back = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s))
        #expect(back.askedToStar)
        #expect(s.forSync().askedToStar)
        #expect(AppSettings().applyingSynced(s).askedToStar)
        #expect(UsageStats.unreportedSettings.contains("askedToStar"))
    }

    /// Route direct GitHub links like addresses entered in the command bar.
    @Test(.bug("https://github.com/VictorKildahl/cra/issues/1334"))
    func cardLinksFollowAirTrafficControl() {
        let home = UUID(), work = UUID()
        var s = AppSettings()
        #expect(UpdatedCardRow.allCases.allSatisfy { $0.routedSpace(s) == nil })
        s.linkRoutes = [LinkRoute(text: "github.com/iYasha/openbrowser/releases", destination: .space(work)),
                        LinkRoute(text: "github.com/sponsors", destination: .space(work))]
        #expect(UpdatedCardRow.whatsNew.routedSpace(s) == work)
        #expect(UpdatedCardRow.issues.routedSpace(s) == nil)
        #expect(LinkRedirectRouting.targetSpace(for: "https://github.com/sponsors/VictorKildahl", currentSpaceID: home,
                                                isStandalone: false, routes: s.linkRoutes, spaceAvailable: { _ in true }) == work)
        s.linkRoutes = [LinkRoute(text: "github.com", destination: .littleWindow(space: nil))]
        #expect(UpdatedCardRow.whatsNew.routedSpace(s) == nil, "a Little Window route keeps it in a tab in the space in use")
    }
}
