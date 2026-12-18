import CoreGraphics
import Foundation
import OpenBrowserCore
import Testing

struct SplitPaneDragTests {
    let a = UUID(), b = UUID(), c = UUID()

    @Test func moveTheThirdPaneToTheRightOfTheSecondLeavingTheFirstFullWidth() throws {
        let frames = [620, 310, 0].map { CGRect(x: 0, y: $0, width: 1100, height: 300) }
        let rows = SplitStacks.lines(of: [a, b, c])
        let drag = try #require(SplitPaneDrag(pane: c, children: rows.order, frames: frames, orientation: .vertical,
                                              grab: CGPoint(x: 18, y: 280), stacks: rows))
        let atRight = drag.placement(at: CGPoint(x: 1088, y: 460))
        #expect(atRight.order == [a, b, c])
        #expect(atRight.orientation == .vertical)
        #expect(atRight.stacks?.lines == [[a], [b, c]])
        var split = SplitData()
        split.orientation = .vertical
        split.focusTabID = c
        let saved = try #require(drag.applying(atRight, to: split))
        #expect(saved.stacks == atRight.stacks)
        #expect(saved.focusTabID == c)
        let atLeft = drag.placement(at: CGPoint(x: 3, y: 460))
        #expect(atLeft.stacks?.lines == [[a], [c, b]])
        #expect(drag.placement(at: CGPoint(x: 800, y: 160), preview: atRight) == drag.original)
        #expect(drag.placement(at: CGPoint(x: 800, y: 460), preview: atRight).order == [a, c, b])
    }

    @Test func moveBetweenColumnsAndPullOutToASeparateColumn() throws {
        let ids = [a, b, c]
        let frames = [0, 410, 820].map { CGRect(x: $0, y: 0, width: 400, height: 800) }
        let drag = try #require(SplitPaneDrag(pane: c, children: ids, frames: frames, stacks: .lines(of: ids)))
        let pair = try #require(drag.placement(at: CGPoint(x: 640, y: 60)).stacks)
        #expect(pair.lines == [[a], [b, c]])
        let grouped = [CGRect(x: 0, y: 0, width: 600, height: 800), CGRect(x: 610, y: 410, width: 610, height: 390),
                       CGRect(x: 610, y: 0, width: 610, height: 400)]
        let again = try #require(SplitPaneDrag(pane: c, children: ids, frames: grouped, stacks: pair))
        #expect(again.placement(at: CGPoint(x: 330, y: 760)).stacks?.lines == [[c, a], [b]])
        let apart = again.placement(at: CGPoint(x: 1210, y: 600))
        #expect(apart.stacks?.lines == [[a], [b], [c]])
        var split = SplitData()
        split.stacks = pair
        let saved = try #require(again.applying(apart, to: split))
        #expect(saved.stacks == nil)
        #expect(saved.widthFactors.count == 3)
    }

    @Test func outerEdgesFlipTheWholeSplitAndPlaceThePaneAtThatEnd() throws {
        let frames = [0, 310, 620].map { CGRect(x: $0, y: 0, width: 300, height: 600) }
        let drag = try #require(SplitPaneDrag(pane: b, children: [a, b, c], frames: frames))
        let top = drag.placement(at: CGPoint(x: 305, y: 592))
        #expect(top.order == [b, a, c])
        #expect(top.orientation == .vertical)
        let bottom = drag.placement(at: CGPoint(x: 900, y: 15))
        #expect(bottom.order == [a, c, b])
        #expect(bottom.orientation == .vertical)
        #expect(drag.placement(at: CGPoint(x: 870, y: 280), preview: bottom).orientation == .horizontal)
        #expect(drag.placement(at: CGPoint(x: 400, y: -2), preview: top) == drag.original)

        let stacked = [310, 0].map { CGRect(x: 0, y: $0, width: 920, height: 300) }
        let reverse = try #require(SplitPaneDrag(pane: b, children: [a, b], frames: stacked, orientation: .vertical))
        #expect(reverse.placement(at: CGPoint(x: 10, y: 280)).order == [b, a])
        let right = reverse.placement(at: CGPoint(x: 914, y: 280))
        #expect(right.order == [a, b])
        #expect(right.orientation == .horizontal)
        var split = SplitData()
        split.orientation = .vertical
        split.widthFactors = [a: 0.7, b: 0.3]
        let flipped = try #require(reverse.applying(right, to: split))
        #expect(flipped.orientation == .horizontal)
        #expect(flipped.widthFactors == split.widthFactors)
        #expect(reverse.applying(reverse.original, to: split) == nil)
        #expect(reverse.applying(right, to: flipped) == nil)
    }

    @Test func draggingAcrossTheToolbarDoesNotAccidentallyFlipTheSplit() throws {
        let frames = [0, 510].map { CGRect(x: $0, y: 0, width: 500, height: 600) }
        let drag = try #require(SplitPaneDrag(pane: a, children: [a, b], frames: frames, grab: CGPoint(x: 20, y: 580)))
        let across = drag.placement(at: CGPoint(x: 740, y: 578))
        #expect(across.orientation == .horizontal)
        #expect(across.order == [b, a])
        let top = drag.placement(at: CGPoint(x: 740, y: 595))
        #expect(top.orientation == .vertical)
        #expect(top.order == [a, b])
        #expect(drag.placement(at: CGPoint(x: 740, y: 575), preview: top) == top)
        #expect(drag.placement(at: CGPoint(x: 740, y: 310), preview: top) == across)
    }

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
