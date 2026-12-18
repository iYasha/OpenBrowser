import CoreGraphics
import Foundation

/// A pane moves among the places visible when the press began. Always pick from those
/// frames, even while other panes are sliding or the pointer crosses several in one step.
public struct SplitPaneDrag {
    public struct Placement: Equatable {
        public let order: [UUID]
        public let orientation: SplitOrientation
        /// Set only when a pane joins or leaves a row or column.
        public let stacks: SplitStacks?

        fileprivate init(order: [UUID], orientation: SplitOrientation, stacks: SplitStacks? = nil) {
            self.order = order
            self.orientation = orientation
            self.stacks = stacks
        }
    }

    public let children: [UUID]
    public let frames: [CGRect]
    public let original: Placement
    private let grab: CGPoint?
    private let stacks: SplitStacks?
    private let area: CGRect
    private let slots: [UUID: CGRect]
    private let source: Int
    public var pane: UUID { children[source] }

    public init?(pane: UUID, children: [UUID], frames: [CGRect], orientation: SplitOrientation = .horizontal,
                 grab: CGPoint? = nil, stacks: SplitStacks? = nil) {
        guard children.count > 1, children.count == frames.count, Set(children).count == children.count, let source = children.firstIndex(of: pane),
              frames.allSatisfy({ !$0.isEmpty }) else { return nil }
        self.children = children
        self.frames = frames
        original = Placement(order: children, orientation: orientation)
        self.grab = grab
        self.stacks = children.count > 2 ? stacks?.pruned(to: children) : nil
        self.area = frames.reduce(CGRect.null) { $0.union($1) }
        self.slots = Dictionary(uniqueKeysWithValues: zip(children, frames))
        self.source = source
    }

    /// Across a row of panes, a top or bottom edge stacks the dragged page with its
    /// neighbour. In a column the left and right edges do the same. With two panes
    /// this just turns the divider. AppKit's Y axis points up.
    public func placement(at point: CGPoint, preview: Placement? = nil, releasing: Bool = false) -> Placement {
        guard area.contains(point) else { return original }
        let sideBySide = original.orientation == .horizontal
        let turning = preview.map { $0.orientation != original.orientation || $0.stacks != nil } ?? false
        // A grip starts inside the toolbar's top and left bands. Don't turn an
        // ordinary drag along the toolbar into a new layout.
        func edge(in frame: CGRect, vertical: Bool) -> Bool? {
            let length = vertical ? frame.height : frame.width
            func offset(_ p: CGPoint) -> CGFloat { vertical ? frame.maxY - p.y : p.x - frame.minX }
            let first = offset(point) < length / 2
            func distance(_ p: CGPoint) -> CGFloat { first ? offset(p) : length - offset(p) }
            let band = min(100, length * 0.18)
            let start = grab.map(distance) ?? .infinity
            guard distance(point) < band, turning || start > band || start < 0 || distance(point) <= start - 6 else { return nil }
            return first
        }
        if let stacks, let target = SplitPaneSwap.dropTarget(at: point, dragged: pane, frames: slots), let frame = slots[target] {
            if let first = edge(in: frame, vertical: sideBySide), stacks.line(of: pane) != stacks.line(of: target) {
                let joined = stacks.stacking(pane, with: target, after: !first)
                return Placement(order: joined.order, orientation: original.orientation, stacks: joined)
            }
            // Pull a member of a stack back out into a line of its own.
            if let line = stacks.line(of: pane), stacks.lines[line].count > 1,
               let first = edge(in: frame, vertical: !sideBySide) {
                let remaining = stacks.pruned(to: children.filter { $0 != pane })
                if let slot = remaining.line(of: target) {
                    let apart = remaining.insertingLine(pane, at: slot + (first ? 0 : 1))
                    return Placement(order: apart.order, orientation: original.orientation, stacks: apart)
                }
            }
        } else if let first = edge(in: area, vertical: sideBySide) {
            var order = children
            order.remove(at: source)
            order.insert(pane, at: first ? 0 : order.count)
            return Placement(order: order, orientation: sideBySide ? .vertical : .horizontal)
        }
        if !releasing, let preview, !frames.contains(where: { $0.contains(point) }) { return preview }
        return Placement(order: order(at: point), orientation: original.orientation)
    }

    /// A flip can keep the original order. Change orientation and slot occupants together.
    public func applying(_ placement: Placement, to data: SplitData) -> SplitData? {
        guard data.orientation == original.orientation, placement != original else { return nil }
        var result = data
        if let stacks = placement.stacks {
            guard stacks.order == placement.order, Set(placement.order) == Set(children), placement.order.count == children.count else { return nil }
            result.stacks = stacks.isStacked ? stacks : nil
            if !stacks.isStacked {
                result.widthFactors = Dictionary(uniqueKeysWithValues: zip(placement.order, stacks.lineFactors))
            }
            return result
        }
        if placement.order != children {
            guard let moved = Self.reordered(data, children: children, order: placement.order) else { return nil }
            result = moved
        }
        result.orientation = placement.orientation
        return result
    }

    /// Keep the last preview while passing through a gap. Releasing there cancels.
    public func order(at point: CGPoint, preview: [UUID]? = nil) -> [UUID] {
        guard area.contains(point), !frames[source].contains(point) else { return children }
        guard let id = SplitPaneSwap.dropTarget(at: point, dragged: pane, frames: slots),
              let target = children.firstIndex(of: id) else { return preview ?? children }
        var order = children
        order.remove(at: source)
        order.insert(pane, at: target)
        return order
    }

    /// Both dragging and the Swap menu keep the size of each place. A grid's sizes and the
    /// lines' shares already belong to places. Only the values keyed by tab need to move.
    public static func reordered(_ data: SplitData, children: [UUID], order: [UUID]) -> SplitData? {
        guard order != children, children.count == order.count, Set(children).count == children.count,
              Set(children) == Set(order) else { return nil }
        let occupants = Dictionary(uniqueKeysWithValues: zip(children, order))
        func remap(_ factors: [UUID: Double]) -> [UUID: Double] {
            Dictionary(uniqueKeysWithValues: factors.map { (occupants[$0.key] ?? $0.key, $0.value) })
        }
        var out = data
        out.widthFactors = remap(data.widthFactors)
        if var stacks = data.stacks {
            stacks.lines = stacks.lines.map { line in line.map { occupants[$0] ?? $0 } }
            stacks.paneFactors = remap(stacks.paneFactors)
            out.stacks = stacks
        }
        return out
    }
}

/// Motion measured on Dia 1.62.1 with two and three panes. The grip pins one point
/// on the page to the pointer. The rest of the page can swing around that point.
public struct SplitPaneLift {
    private let grab: CGPoint
    private let lever: CGVector
    private let start: TimeInterval
    private var point: CGPoint
    private var lastMove: TimeInterval

    // Components of a damped oscillation and the quicker initial response. Keeping
    // their amplitudes lets a new movement carry on from any point in the swing.
    private var cosine: CGFloat = 0
    private var sine: CGFloat = 0
    private var initial: CGFloat = 0

    public init(frame: CGRect, grab: CGPoint, time: TimeInterval) {
        self.grab = grab
        point = grab
        lever = CGVector(dx: frame.midX - grab.x, dy: frame.midY - grab.y)
        start = time
        lastMove = time
    }

    public mutating func move(to next: CGPoint, time: TimeInterval) {
        guard point != next else { return }
        advance(to: time)
        // Only movement across the line from the grip to the centre turns the page.
        // Bound the leverage near the centre for drags on the rest of the toolbar.
        let distanceSquared = max(lever.dx * lever.dx + lever.dy * lever.dy, 40 * 40)
        let turn = ((next.x - point.x) * lever.dy - (next.y - point.y) * lever.dx) / distanceSquared
        cosine += 0.7 * turn
        sine += 0.07 * turn
        initial += 0.7 * turn
        point = next
    }

    private mutating func advance(to time: TimeInterval) {
        let dt = max(0, time - lastMove)
        lastMove = time
        let damping = exp(-8.5 * dt)
        let c = cos(9.9 * dt), s = sin(9.9 * dt)
        (cosine, sine) = (damping * (cosine * c + sine * s), damping * (sine * c - cosine * s))
        initial *= exp(-25 * dt)
    }

    public func settled(at time: TimeInterval) -> Bool {
        time - lastMove >= 0.85
    }

    /// A transform in the parent view's coordinates. The closed-form response fits
    /// Dia's measured tilt at 60 Hz and is independent of the display refresh rate.
    public func transform(at time: TimeInterval, reducedMotion: Bool = false) -> CGAffineTransform {
        var sample = self
        sample.advance(to: time)
        let angle = reducedMotion || settled(at: time) ? 0 : min(0.12, max(-0.12, sample.cosine - sample.initial))
        let progress = reducedMotion ? 1 : PeekLayout.Curve.easeOut((time - start) / 0.18)
        let scale = 1 - 0.35 * progress
        return CGAffineTransform(translationX: point.x, y: point.y)
            .rotated(by: angle)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: -grab.x, y: -grab.y)
    }
}
