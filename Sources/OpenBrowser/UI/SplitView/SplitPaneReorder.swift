import AppKit

/// The page stays in its own card and keeps rendering. Only the lifted layer follows the
/// mouse. The other pages lay out once per change of destination.
@MainActor
final class SplitPaneReorder: NSObject {
    let drag: SplitPaneDrag
    private let card: PaneCardView
    private var lift: SplitPaneLift
    private var displayLink: CADisplayLink?
    private let shadow = CALayer()
    private let otherBars: [NSView]
    private(set) var order: [UUID]
    private let animated = !ReduceMotion.isOn
    private static let slideKey = "paneSlide"

    init?(card: PaneCardView, cards: [PaneCardView], press: CGPoint) {
        guard let layer = card.layer, let parent = layer.superlayer,
              let drag = SplitPaneDrag(pane: card.tabID, children: cards.map(\.tabID), frames: cards.map(\.frame)) else { return nil }
        self.drag = drag
        self.card = card
        lift = SplitPaneLift(frame: card.frame, grab: press, time: CACurrentMediaTime())
        otherBars = cards.filter { $0 !== card }.map(\.toolbarHost)
        order = drag.children
        super.init()
        card.window?.disableCursorRects()
        NSCursor.closedHand.push()
        card.lifted = true
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.removeAnimation(forKey: Self.slideKey)
        layer.zPosition = 2
        shadow.bounds = layer.bounds
        shadow.anchorPoint = layer.anchorPoint
        shadow.position = layer.position
        shadow.shadowPath = CGPath(roundedRect: layer.bounds, cornerWidth: card.cornerRadius, cornerHeight: card.cornerRadius, transform: nil)
        shadow.shadowOpacity = 0.38
        shadow.shadowRadius = 22
        shadow.shadowOffset = CGSize(width: 0, height: -10)
        shadow.zPosition = 1
        parent.addSublayer(shadow)
        CATransaction.commit()
        dimOtherBars(true)
        follow(press)
    }

    /// Move the other cards into the proposed order, leaving the source at its original
    /// size under the lift transform. The empty place shows the window's backdrop.
    func preview(in layout: inout SplitPaneLayout.Result) {
        for (id, frame) in zip(order, drag.frames) where id != drag.pane { layout.frames[id] = frame }
    }

    func move(to point: CGPoint, in shell: ShellView) {
        follow(point)
        let next = drag.order(at: point, preview: order)
        guard next != order else { return }
        order = next
        slide(in: shell) { shell.layoutContentChildren() }
    }

    func end() {
        displayLink?.invalidate()
        displayLink = nil
        NSCursor.pop()
        card.window?.enableCursorRects()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shadow.removeFromSuperlayer()
        card.layer?.transform = CATransform3DIdentity
        card.layer?.zPosition = 0
        card.lifted = false
        CATransaction.commit()
        dimOtherBars(false)
    }

    private func dimOtherBars(_ dim: Bool) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animated ? 0.15 : 0
            for bar in otherBars { bar.animator().alphaValue = dim ? 0.35 : 1 }
        }
    }

    private func follow(_ point: CGPoint) {
        let time = CACurrentMediaTime()
        lift.move(to: point, time: time)
        drawLift(at: time)
        if animated, displayLink == nil {
            let link = card.displayLink(target: self, selector: #selector(step))
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
        NSCursor.closedHand.set()
    }

    /// A stopped pointer still leaves the card swinging briefly.
    @objc private func step(_ link: CADisplayLink) {
        let time = CACurrentMediaTime()
        drawLift(at: time)
        if lift.settled(at: time) {
            link.invalidate()
            displayLink = nil
        }
    }

    private func drawLift(at time: CFTimeInterval) {
        guard let layer = card.layer else { return }
        var motion = lift.transform(at: time, reducedMotion: !animated)
        // Core Animation acts about layer.position. Convert the parent's transform
        // to that origin so both the shadow and the page pivot at the grip.
        let anchor = layer.position
        let shifted = anchor.applying(motion)
        motion.tx = shifted.x - anchor.x
        motion.ty = shifted.y - anchor.y
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = CATransform3DMakeAffineTransform(motion)
        shadow.transform = layer.transform
        CATransaction.commit()
    }

    /// Capture the full transform, including the angle at release. The bounding
    /// rectangle of a tilted card would stretch the page as it lands.
    private struct Pose {
        let position: CGPoint
        let size: CGSize
        let transform: CATransform3D

        init(_ layer: CALayer) {
            let shown = layer.presentation() ?? layer
            position = shown.position
            size = shown.bounds.size
            transform = shown.transform
        }

        func relative(to layer: CALayer) -> CATransform3D {
            let scale = CATransform3DScale(transform, size.width / layer.bounds.width, size.height / layer.bounds.height, 1)
            return CATransform3DConcat(scale, CATransform3DMakeTranslation(position.x - layer.position.x, position.y - layer.position.y, 0))
        }
    }

    /// On a reversal start the next spring at the visible position, even mid-slide.
    func slide(in shell: ShellView, layout: () -> Void) {
        guard animated else { layout(); return }
        let old = shell.paneCards.map { ($0, $0.layer.map(Pose.init), $0.frame) }
        layout()
        for (view, shown, previous) in old {
            guard let layer = view.layer, let shown, !layer.bounds.isEmpty,
                  previous != view.frame || (view === card && !card.lifted) else { continue }
            // Both the neighbours and the released pane followed this critically
            // damped spring in Dia, covering 90% of the distance in 200 ms.
            let slide = CASpringAnimation(perceptualDuration: 0.32, bounce: 0)
            slide.keyPath = "transform"
            slide.fromValue = NSValue(caTransform3D: shown.relative(to: layer))
            slide.toValue = NSValue(caTransform3D: CATransform3DIdentity)
            slide.duration = slide.settlingDuration
            layer.add(slide, forKey: Self.slideKey)
            if view === card {
                let raised = CABasicAnimation(keyPath: "zPosition")
                raised.fromValue = 2
                raised.toValue = 2
                raised.duration = slide.duration
                layer.add(raised, forKey: "paneRaised")
            }
        }
    }
}

extension ShellView {
    func movePane(_ id: UUID, phase: PaneMoveGesture.Phase, commit: (SplitPaneDrag, [UUID]) -> Void) {
        guard let window else { return }
        func local(_ screen: CGPoint) -> CGPoint { contentContainer.convert(window.convertPoint(fromScreen: screen), from: nil) }
        switch phase {
        case .began(let point):
            cancelPaneMove()
            guard let card = card(for: id), !contentFullscreen, dropPreview == nil,
                  let reorder = SplitPaneReorder(card: card, cards: paneCards, press: local(point)) else { return }
            paneReorder = reorder
            layoutContentChildren()
            refreshBackdropCutout()
        case .moved(let point):
            guard let reorder = paneReorder, reorder.drag.pane == id else { return }
            reorder.move(to: local(point), in: self)
        case .ended(let point):
            guard let reorder = paneReorder, reorder.drag.pane == id else { return }
            let order = point.map { reorder.drag.order(at: local($0)) } ?? reorder.drag.children
            finishPaneMove(reorder) {
                if order != reorder.drag.children { commit(reorder.drag, order) }
            }
        }
    }

    @discardableResult
    func cancelPaneMove() -> Bool {
        guard let reorder = paneReorder else { return false }
        finishPaneMove(reorder) {}
        return true
    }

    private func finishPaneMove(_ reorder: SplitPaneReorder, commit: () -> Void) {
        paneReorder = nil
        reorder.slide(in: self) {
            reorder.end()
            commit()
            layoutContentChildren()
        }
        refreshBackdropCutout()
    }
}
