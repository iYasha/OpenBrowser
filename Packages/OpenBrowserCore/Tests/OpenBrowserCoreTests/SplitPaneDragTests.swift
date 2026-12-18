import CoreGraphics
import Foundation
import OpenBrowserCore
import Testing

struct SplitPaneDragTests {
    let a = UUID(), b = UUID(), c = UUID()

    @Test func liftStaysUnderTheGripEvenNearAnEdge() {
        let frame = CGRect(x: 0, y: 0, width: 477, height: 1023)
        let grab = CGPoint(x: 25, y: 1002)
        var lift = SplitPaneLift(frame: frame, grab: grab, time: 0)
        #expect(lift.transform(at: 0) == .identity)
        #expect(abs(lift.transform(at: 0.09).a - 0.76) < 0.01)
        #expect(lift.transform(at: 0.18).a == 0.65)
        let pointer = CGPoint(x: 470, y: 202)
        lift.move(to: pointer, time: 1)
        for t in [1.0, 1.05, 1.2, 2] {
            let held = grab.applying(lift.transform(at: t))
            #expect(abs(held.x - pointer.x) < 0.001)
            #expect(abs(held.y - pointer.y) < 0.001)
        }
        let still = lift.transform(at: 1.05, reducedMotion: true)
        #expect(still.a == 0.65 && still.b == 0)
        #expect(frame.applying(still).minY < 0)
    }

    // Dia 1.62.1, 60 Hz. Move the handle 200 pt right in one step, then hold it still.
    @Test func aSidewaysMoveSwingsBackPastUprightAndSettles() {
        let grab = CGPoint(x: 25, y: 1002)
        for (width, degrees) in [(477.0, 4.4), (718.0, 3.5)] {
            var lift = SplitPaneLift(frame: CGRect(x: 0, y: 0, width: width, height: 1023), grab: grab, time: 0)
            lift.move(to: CGPoint(x: 225, y: 1002), time: 1)
            func angle(_ time: Double) -> Double {
                let t = lift.transform(at: time)
                return atan2(t.b, t.a) * 180 / .pi
            }
            #expect(abs(angle(1.05) + degrees) < 0.15)
            #expect(abs(angle(1.26) - degrees * 0.27) < 0.12)
            #expect(angle(2) == 0)
        }
    }

    @Test func verticalDragAndReversalUseTheSamePivotAndLimit() {
        var lift = SplitPaneLift(frame: CGRect(x: 0, y: 0, width: 477, height: 1023), grab: CGPoint(x: 27, y: 1002), time: 0)
        lift.move(to: CGPoint(x: 27, y: 818), time: 1)
        let down = lift.transform(at: 1.05)
        #expect(abs(atan2(down.b, down.a) * 180 / .pi - 1.75) < 0.1)
        lift.move(to: CGPoint(x: 1127, y: 818), time: 1.05)
        let fast = lift.transform(at: 1.1)
        #expect(abs(atan2(fast.b, fast.a) + 0.12) < 0.001)
        lift.move(to: CGPoint(x: 27, y: 818), time: 1.1)
        #expect(lift.transform(at: 1.16).b > 0)
    }

    @Test func previewUsesTheOriginalSlotsEvenOnAReversalOrFastJump() throws {
        let frames = [0, 310, 620].map { CGRect(x: $0, y: 0, width: 300, height: 600) }
        let drag = try #require(SplitPaneDrag(pane: a, children: [a, b, c], frames: frames))
        #expect(drag.order(at: CGPoint(x: 810, y: 80)) == [b, c, a])
        #expect(drag.order(at: CGPoint(x: 340, y: 80)) == [b, a, c])
        #expect(drag.order(at: CGPoint(x: 10, y: 80)) == [a, b, c])
        #expect(drag.order(at: CGPoint(x: 305, y: 80)) == [a, b, c])
        #expect(drag.order(at: CGPoint(x: 615, y: 80), preview: [b, a, c]) == [b, a, c])
        #expect(drag.order(at: CGPoint(x: 810, y: -1)) == [a, b, c])
    }

    @Test func verticalAndStackedLayoutsUseBothCoordinates() throws {
        let frames = [CGRect(x: 0, y: 0, width: 300, height: 600),
                      CGRect(x: 310, y: 310, width: 300, height: 290),
                      CGRect(x: 310, y: 0, width: 300, height: 300)]
        let drag = try #require(SplitPaneDrag(pane: c, children: [a, b, c], frames: frames))
        #expect(drag.order(at: CGPoint(x: 400, y: 500)) == [a, c, b])
        #expect(drag.order(at: CGPoint(x: 100, y: 100)) == [c, a, b])
        #expect(drag.order(at: CGPoint(x: 400, y: 200)) == [a, b, c])
    }

    @Test func movingAcrossAStackPreservesSlotSizesAndSparseFactors() throws {
        var data = SplitData()
        data.stacks = SplitStacks(lines: [[a], [b, c]], lineFactors: [0.6, 0.4], paneFactors: [b: 0.25, c: 0.75])
        data.widthFactors = [a: 0.7, c: 0.1]
        data.grid = SplitGridFactors(columns: [0.4, 0.6], rows: [0.3, 0.7])
        let moved = try #require(SplitPaneDrag.reordered(data, children: [a, b, c], order: [b, c, a]))
        #expect(moved.widthFactors == [b: 0.7, a: 0.1])
        #expect(moved.stacks?.lines == [[b], [c, a]])
        #expect(moved.stacks?.paneFactors == [c: 0.25, a: 0.75])
        #expect(moved.stacks?.lineFactors == data.stacks?.lineFactors)
        #expect(moved.grid == data.grid)
        #expect(SplitPaneDrag.reordered(moved, children: [b, c, a], order: [a, b, c]) == data)
    }

    @Test func invalidOrUnchangedOrdersCannotOverwriteASplit() {
        let data = SplitData()
        for order in [[a, b], [b], [b, c], [a, a], [b, a, a]] {
            #expect(SplitPaneDrag.reordered(data, children: [a, b], order: order) == nil)
        }
        let f = CGRect(x: 0, y: 0, width: 400, height: 400)
        #expect(SplitPaneDrag(pane: a, children: [a], frames: [f]) == nil)
        #expect(SplitPaneDrag(pane: c, children: [a, b], frames: [f, f]) == nil)
        #expect(SplitPaneDrag(pane: b, children: [a, b], frames: [f]) == nil)
    }
}
