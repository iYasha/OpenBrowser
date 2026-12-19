import AppKit
import QuartzCore

/// The banner inside an affected pane card while MCP `browser_headers` overrides are active or paused: a PageBannerView
/// (UI audit D4) reading "Headers changed by <agent>", with Pause (or Resume) and Stop, and a ✕ that hides it to the strip
/// (HeaderOverrideStripView). The header names and rules are in its tooltip. Stop clears the agent's rules; it is a
/// plain button, not red: nothing is confirmed on the strip.
final class HeaderOverrideBannerView: PageBannerView {
    var onDismiss: (() -> Void)?
    var onTogglePause: (() -> Void)?
    var onAbort: (() -> Void)?

    private var summary: BrowserHeaders.BannerSummary?
    private var lastAppliedTier: BrowserHeaders.BannerLayoutTier?
    private var lastAppliedSummary: BrowserHeaders.BannerSummary?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        onClose = { [weak self] in self?.onDismiss?() }
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(with summary: BrowserHeaders.BannerSummary) {
        self.summary = summary
        toolTip = summary.bannerToolTip  // keeps AppKit's tooltip: a list of the headers, past ArcTooltip's three lines
        updateForCurrentWidth(force: true)
    }

    /// The words and buttons for the pane's width: whole on a wide pane, shorter on a split, glyph buttons on a narrow one.
    private func updateForCurrentWidth(force: Bool = false) {
        guard let summary else { return }
        let tier = BrowserHeaders.bannerLayoutTier(width: bounds.width > 0 ? Double(bounds.width) : 600)
        guard force || tier != lastAppliedTier || summary != lastAppliedSummary else { return }
        lastAppliedTier = tier
        lastAppliedSummary = summary
        let paused = summary.isPaused
        let titles = PageBanner.headerButtons(paused: paused)
        let glyphs = tier == .compactAll
        let state: PageBanner.State = paused ? .paused : summary.hasConflict ? .conflict : .active
        let symbol = paused ? "pause.circle.fill" : summary.hasConflict ? "exclamationmark.triangle.fill" : "arrow.left.arrow.right"
        show(symbol: symbol, text: summary.bannerText(for: tier), buttons: [
            Button(title: titles[0], symbol: glyphs ? (paused ? "play.fill" : "pause.fill") : nil,
                   toolTip: paused ? "Resume the header changes" : "Pause the header changes (the rules are kept)",
                   run: { [weak self] in self?.onTogglePause?() }),
            Button(title: titles[1], symbol: glyphs ? "stop.fill" : nil,
                   toolTip: "Clear \(summary.agentDisplayLabel)'s header changes now",
                   run: { [weak self] in self?.onAbort?() }),
        ], state: state)
    }

    override func layout() {
        updateForCurrentWidth()
        super.layout()
    }
}

/// Zero-occlusion 6 pt hit strip (a 4 pt bar of the banner's rim colour) placed above an affected pane when its banner is
/// hidden with its ✕.
/// Hovering highlights the strip with details; clicking re-expands the full `HeaderOverrideBannerView`.
final class HeaderOverrideStripView: NSView {
    static let height: CGFloat = 6

    var onExpand: (() -> Void)?
    /// When docked inside a `PaneCardView`, fills the full 6 pt band edge-to-edge with zero transparent slits
    /// so the window Space gradient cannot bleed between the toolbar and the page.
    var fillsEdgeToEdge = false {
        didSet {
            guard fillsEdgeToEdge != oldValue else { return }
            needsLayout = true
            applyColors()
        }
    }

    private let barView = NSView()
    private var summary: BrowserHeaders.BannerSummary?
    private var hovered = false
    private var trackingArea: NSTrackingArea?
    private var reduceTransparencyObserver: NSObjectProtocol?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        barView.wantsLayer = true
        barView.layer?.cornerCurve = .continuous
        barView.layer?.cornerRadius = 2
        addSubview(barView)

        reduceTransparencyObserver = NotificationCenter.default.addObserver(
            forName: ReduceTransparency.changed,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyColors() }
        }
    }

    deinit {
        if let reduceTransparencyObserver {
            NotificationCenter.default.removeObserver(reduceTransparencyObserver)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(with summary: BrowserHeaders.BannerSummary) {
        self.summary = summary
        toolTip = summary.stripToolTip  // keeps AppKit's tooltip: a list of the headers, past ArcTooltip's three lines
        applyColors()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func layout() {
        super.layout()
        if fillsEdgeToEdge {
            barView.frame = bounds
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            barView.layer?.cornerRadius = 0
            CATransaction.commit()
        } else {
            let barHeight: CGFloat = 4
            let y = floor((bounds.height - barHeight) / 2)
            barView.frame = NSRect(x: 0, y: max(0, y), width: bounds.width, height: min(barHeight, bounds.height))
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            barView.layer?.cornerRadius = 2
            CATransaction.commit()
        }
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        applyColors()
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        applyColors()
    }

    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        hovered = false
        applyColors()
        let point = convert(event.locationInWindow, from: nil)
        if bounds.contains(point) {
            onExpand?()
        }
    }

    /// The banner's rim (OpenBrowserCore PageBanner, UI audit D4): amber for rules in force, grey paused, red for a conflict,
    /// a little see-through at rest unless it fills the band or Reduce transparency is on.
    private func applyColors() {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let reduceTransparency = ReduceTransparency.shared.isOn
        let paused = summary?.isPaused == true
        let conflict = !paused && summary?.hasConflict == true
        let alpha: CGFloat = fillsEdgeToEdge ? 1.0 : (hovered ? 1.0 : (reduceTransparency ? 0.95 : (paused ? 0.84 : 0.88)))
        let rim = PageBanner.tones(paused ? .paused : conflict ? .conflict : .active, dark: dark).rim
        let barColor = NSColor(srgbRed: rim.rgb.r, green: rim.rgb.g, blue: rim.rgb.b, alpha: alpha)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        barView.layer?.backgroundColor = barColor.cgColor
        CATransaction.commit()
    }
}
