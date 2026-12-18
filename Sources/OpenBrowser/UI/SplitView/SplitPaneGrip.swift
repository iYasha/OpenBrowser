import AppKit

/// The same drag as the toolbar, with a visible affordance that stays put as the bar
/// reveals its other controls. NSControl keeps the window's title strip out of the drag.
final class SplitPaneGrip: NSControl, PointerHovering {
    private var ink = NSColor.secondaryLabelColor
    private var hover = NSColor.clear
    private(set) var pointerHovered = false
    private var bar: PaneToolbarView? { superview as? PaneToolbarView }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.cornerCurve = .continuous
        toolTip = "Drag to a pane’s edge to split it, its center to reorder, or the sidebar to separate. Right-click for more options."
        setAccessibilityElement(true)
        setAccessibilityRole(.handle)
        setAccessibilityLabel("Move split pane")
        setAccessibilityHelp(toolTip)
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(ink: NSColor, hover: NSColor, prominent: Bool) {
        self.ink = ink.withAlphaComponent(ink.alphaComponent * (prominent ? 0.85 : 0.55))
        self.hover = hover
        pointerHoverChecked(pointerHovered)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        ink.setFill()
        for x in [-2.5, 2.5] as [CGFloat] {
            for y in [-2.5, 2.5] as [CGFloat] {
                NSBezierPath(ovalIn: NSRect(x: bounds.midX + x - 1.25, y: bounds.midY + y - 1.25, width: 2.5, height: 2.5)).fill()
            }
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackPointer()
    }
    func pointerHoverChecked(_ inside: Bool) {
        pointerHovered = inside
        layer?.backgroundColor = (inside ? hover : .clear).cgColor
    }
    override func mouseEntered(with event: NSEvent) { pointerHoverChecked(true) }
    override func mouseExited(with event: NSEvent) { pointerHoverChecked(false) }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func menu(for event: NSEvent) -> NSMenu? { bar?.gripMenu() }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { bar?.mouseDown(with: event) }
    override func mouseDragged(with event: NSEvent) { bar?.mouseDragged(with: event) }
    override func mouseUp(with event: NSEvent) { bar?.mouseUp(with: event) }
}
