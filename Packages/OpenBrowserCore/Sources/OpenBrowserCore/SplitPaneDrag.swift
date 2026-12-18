import CoreGraphics
import Foundation

/// A pane moves among the places visible when the press began. Always pick from those
/// frames, even while other panes are sliding or the pointer crosses several in one step.
public struct SplitPaneDrag {
    public let children: [UUID]
    public let frames: [CGRect]
    private let area: CGRect
    private let slots: [UUID: CGRect]
    private let source: Int
    public var pane: UUID { children[source] }

    public init?(pane: UUID, children: [UUID], frames: [CGRect]) {
        guard children.count > 1, children.count == frames.count, Set(children).count == children.count, let source = children.firstIndex(of: pane),
              frames.allSatisfy({ !$0.isEmpty }) else { return nil }
        self.children = children
        self.frames = frames
        self.area = frames.reduce(CGRect.null) { $0.union($1) }
        self.slots = Dictionary(uniqueKeysWithValues: zip(children, frames))
        self.source = source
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
