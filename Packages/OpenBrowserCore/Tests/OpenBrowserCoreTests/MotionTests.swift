import Foundation
import OpenBrowserCore
import Testing

/// One rule for every motion under System Settings ▸ Accessibility ▸ Display ▸ Reduce motion (UI audit F2): slides
/// cross-fade, scales, overshoots and turns fade, loops stand still, and nothing changes with the switch off.
struct MotionTests {
    @Test func reduceMotionTurnsEachKindIntoItsCalmForm() {
        let table: [(Motion.Kind, Motion.Calm)] = [
            (.slide, .fade(0.15)),
            (.scale, .fade(0.12)),
            (.overshoot, .fade(0.12)),
            (.turn, .fade(0.12)),
            (.loop, .still),
            (.fade, .asDesigned),
        ]
        for (kind, calm) in table {
            #expect(Motion.reduced(kind) == calm, "\(kind)")
            #expect(Motion.calm(kind, reduceMotion: true) == calm, "\(kind)")
        }
        // Every kind is in the table: a new one has to say what it becomes.
        #expect(Set(table.map { "\($0.0)" }) == Set(Motion.Kind.allCases.map { "\($0)" }))
    }

    /// With the switch off Arc's motion runs as measured: the pager's spring, the loading bar's sweep, the toast's pop.
    @Test func withReduceMotionOffEveryMotionRunsAsDesigned() {
        for kind in Motion.Kind.allCases {
            #expect(Motion.calm(kind, reduceMotion: false) == .asDesigned, "\(kind)")
            #expect(Motion.calm(kind, reduceMotion: false).fadeDuration == nil, "\(kind)")
        }
    }

    /// Nothing that moves is left moving: every calm form lands at once, and its fade is short enough not to hold up
    /// what comes next.
    @Test func noCalmFormMovesAndEveryFadeIsShort() {
        for kind in Motion.Kind.allCases where kind != .fade {
            let calm = Motion.reduced(kind)
            #expect(!calm.moves, "\(kind)")
            if let d = calm.fadeDuration { #expect(d > 0 && d <= 0.2, "\(kind)") }
        }
        #expect(Motion.reduced(.loop).fadeDuration == nil)
        #expect(Motion.calm(.slide, reduceMotion: false).moves)
        #expect(Motion.reduced(.fade).moves, "a fade was already calm and runs as it is")
    }

    /// The loading bar under Reduce motion: the waiting pill, still and lit at 76 %, whether the page is waiting or
    /// loading; it never widens into the sweeping track, and goes with a 0.2 s fade, without shrinking.
    @Test func theLoadingBarHoldsTheStillPillWithReduceMotionOn() {
        #expect(LoadingIndicator.still(.hidden) == nil)
        for phase in [LoadingIndicator.Phase.waiting, .loading] {
            let pill = LoadingIndicator.still(phase)
            #expect(pill?.width == 48, "\(phase)")
            #expect(pill?.opacity == 0.76, "\(phase)")
        }
        #expect(LoadingIndicator.stillFinishDuration == 0.2)
    }

    /// Peek under Reduce motion: the card neither grows out of the link nor shrinks back into it; it fades in or out
    /// where it stands, its buttons with it.
    @Test func aPeekFadesInPlaceWithReduceMotionOn() {
        let card = CGRect(x: 100, y: 80, width: 900, height: 600)
        let d = Motion.quickFade
        let first = PeekLayout.fading(card, appearing: true, at: 0, duration: d)
        let last = PeekLayout.fading(card, appearing: true, at: d, duration: d)
        #expect(first.frame == card && last.frame == card)
        #expect(first.cardOpacity == 0 && first.buttonsOpacity == 0)
        #expect(last.cardOpacity == 1 && last.buttonsOpacity == 1)
        let mid = PeekLayout.fading(card, appearing: true, at: d / 2, duration: d)
        #expect(mid.frame == card && mid.cardOpacity > 0 && mid.cardOpacity < 1)
        let gone = PeekLayout.fading(card, appearing: false, at: d, duration: d)
        #expect(gone.frame == card && gone.cardOpacity == 0 && gone.buttonsOpacity == 0)
        #expect(PeekLayout.fading(card, appearing: false, at: 0, duration: d).cardOpacity == 1)
    }
}
