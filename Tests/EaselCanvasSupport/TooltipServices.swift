import AppKit

/// ArcTooltip as far as the canvas uses it (a link card's tip), its words kept for the test to read.
final class ArcTooltipAnchorView: NSView {
    var text = ""
    var subtitle: String?
    var followsCursor = false
    func withdrawTip() {}
}

@MainActor
final class ArcTooltipController {
    static let shared = ArcTooltipController()
    func mouseMoved(in view: ArcTooltipAnchorView) {}
}
