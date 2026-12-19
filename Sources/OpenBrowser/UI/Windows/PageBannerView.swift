import AppKit
import QuartzCore

/// One strip over a page an agent touched (OpenBrowserCore PageBanner, UI audit D4): a leading symbol, one line of 12 pt
/// text, borderless buttons that take a wash under the pointer, and a trailing ✕ (Hide), in Light and Dark. The header
/// banner (HeaderOverrideBannerView) and the handoff banner (LittleHandoffBannerView) are both this, each with its own
/// words and buttons. Before, they were two strips with the only Aqua bezel buttons over a page, and the handoff one was
/// a single dark brown on a light Mac too.
///
/// Hidden (`isCollapsed`), the banner is a 4 pt rim of its colour across the top of the page, so what it is about still
/// shows; a click on the rim (or VoiceOver's Show) brings it back.
class PageBannerView: NSView {
    static let height = CGFloat(PageBanner.height)

    struct Button {
        let title: String
        /// A glyph instead of the title, where the strip is narrow (the title is still its name).
        var symbol: String? = nil
        var toolTip: String? = nil
        let run: () -> Void
    }

    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private var buttons: [PageBannerButton] = []
    private var actions: [() -> Void] = []
    private let closeButton = PageBannerButton()
    private let hairline = NSView()
    private var reduceTransparencyObserver: NSObjectProtocol?
    private(set) var state = PageBanner.State.active
    /// The ✕: hides the banner. What hiding means is the kind's own (the header banner's is the service's dismiss).
    var onClose: (() -> Void)?
    /// A click on the rim of a collapsed banner.
    var onExpand: (() -> Void)?
    /// Hidden: only the rim shows, and it takes the click that brings the banner back.
    var isCollapsed = false {
        didSet {
            guard isCollapsed != oldValue else { return }
            for v in [iconView, label, closeButton, hairline] { v.isHidden = isCollapsed }
            buttons.forEach { $0.isHidden = isCollapsed }
            setAccessibilityLabel(isCollapsed ? "\(label.stringValue) (hidden)" : label.stringValue)
            updateAccessibilityActions()
            applyColors()
            window?.invalidateCursorRects(for: self)
            needsLayout = true
        }
    }
    /// The height the banner takes over the page now: the strip, or the rim once hidden.
    var shownHeight: CGFloat { isCollapsed ? CGFloat(PageBanner.rim) : Self.height }

    var displayedText: String { label.stringValue }
    var buttonTitles: [String] { buttons.map(\.name) }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerCurve = .continuous
        iconView.imageScaling = .scaleProportionallyDown
        addSubview(iconView)
        label.font = .systemFont(ofSize: CGFloat(PageBanner.textSize), weight: .medium)
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        addSubview(label)
        closeButton.setUp(name: PageBanner.closeTitle, symbol: "xmark", toolTip: PageBanner.closeTitle)
        closeButton.target = self
        closeButton.action = #selector(closePressed)
        addSubview(closeButton)
        hairline.wantsLayer = true
        addSubview(hairline)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        reduceTransparencyObserver = NotificationCenter.default.addObserver(forName: ReduceTransparency.changed, object: nil,
                                                                            queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyColors() }
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit {
        if let reduceTransparencyObserver { NotificationCenter.default.removeObserver(reduceTransparencyObserver) }
    }

    /// Shows `text` after `symbol`, with `buttons` before the ✕, coloured for `state`.
    func show(symbol: String, text: String, buttons new: [Button], state: PageBanner.State) {
        self.state = state
        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        label.stringValue = text
        setAccessibilityLabel(isCollapsed ? "\(text) (hidden)" : text)
        if buttons.count != new.count {
            buttons.forEach { $0.removeFromSuperview() }
            buttons = new.map { _ in
                let b = PageBannerButton()
                b.target = self
                b.action = #selector(buttonPressed(_:))
                b.isHidden = isCollapsed
                addSubview(b)
                return b
            }
        }
        for (b, spec) in zip(buttons, new) { b.setUp(name: spec.title, symbol: spec.symbol, toolTip: spec.toolTip) }
        actions = new.map(\.run)
        updateAccessibilityActions()
        applyColors()
        needsLayout = true
    }

    private func updateAccessibilityActions() {
        if isCollapsed {
            setAccessibilityCustomActions([NSAccessibilityCustomAction(name: "Show") { [weak self] in self?.onExpand?(); return true }])
            return
        }
        let named = zip(buttons.map(\.name), actions).map { name, run in NSAccessibilityCustomAction(name: name) { run(); return true } }
        setAccessibilityCustomActions(named + [NSAccessibilityCustomAction(name: PageBanner.closeTitle) { [weak self] in
            self?.closePressed()
            return true
        }])
    }

    /// The colours for the banner's state in its appearance now: the strip, or the rim once hidden.
    func applyColors() {
        let tones = PageBanner.tones(state, dark: isDark)
        let opaque = ReduceTransparency.shared.isOn
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = (isCollapsed ? Self.color(tones.rim) : Self.color(tones.background, opaque: opaque)).cgColor
        hairline.layer?.backgroundColor = Self.color(tones.hairline, opaque: opaque).cgColor
        CATransaction.commit()
        let ink = Self.color(tones.ink)
        label.textColor = ink
        iconView.contentTintColor = ink
        for b in buttons { b.tint(ink, wash: Self.color(tones.wash)) }
        closeButton.tint(Self.color(tones.secondary), wash: Self.color(tones.wash))
    }

    var isDark: Bool { effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

    static func color(_ tone: PageBanner.Tone, opaque: Bool = false) -> NSColor {
        NSColor(srgbRed: tone.rgb.r, green: tone.rgb.g, blue: tone.rgb.b, alpha: opaque ? 1 : tone.alpha)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    override func layout() {
        super.layout()
        let b = bounds
        hairline.frame = NSRect(x: 0, y: 0, width: b.width, height: 1)
        let side: CGFloat = 22
        closeButton.frame = NSRect(x: b.width - 6 - side, y: floor((b.height - side) / 2), width: side, height: side)
        var x = closeButton.frame.minX - 4
        for button in buttons.reversed() {
            let w = button.fittingWidth
            x -= w
            button.frame = NSRect(x: x, y: floor((b.height - side) / 2), width: w, height: side)
            x -= 2
        }
        let icon: CGFloat = 14
        iconView.frame = NSRect(x: 12, y: floor((b.height - icon) / 2), width: icon, height: icon)
        let labelX = iconView.frame.maxX + 8
        label.frame = NSRect(x: labelX, y: floor((b.height - 16) / 2), width: max(0, x - 8 - labelX), height: 16)
    }

    // The rim of a hidden banner is one button: the pointing hand over it, a click brings the banner back.
    override func resetCursorRects() {
        if isCollapsed { addCursorRect(bounds, cursor: .pointingHand) }
    }

    override func mouseDown(with event: NSEvent) { if !isCollapsed { super.mouseDown(with: event) } }

    override func mouseUp(with event: NSEvent) {
        guard isCollapsed else { return super.mouseUp(with: event) }
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onExpand?() }
    }

    @objc private func closePressed() { onClose?() }

    @objc private func buttonPressed(_ sender: PageBannerButton) {
        guard let i = buttons.firstIndex(of: sender), actions.indices.contains(i) else { return }
        actions[i]()
    }

    /// openbrowser://debug?pageBannerPress: a button pressed by its title ("Hide" for the ✕, "rim" for the rim of a
    /// hidden banner), as a click would. False when there is no such button showing.
    func press(_ title: String) -> Bool {
        if isCollapsed {
            guard title == "rim" else { return false }
            onExpand?()
            return true
        }
        if title == PageBanner.closeTitle { closePressed(); return true }
        guard let b = buttons.first(where: { $0.name == title }) else { return false }
        buttonPressed(b)
        return true
    }

    /// openbrowser://debug?pageBannerState: "'Headers changed by Claude' buttons Pause, Stop, Hide light active", or
    /// "rim 4 pt light active" once hidden.
    var debugState: String {
        let look = "\(isDark ? "dark" : "light") \(state)"
        if isCollapsed { return "rim \(Int(frame.height)) pt \(look)" }
        let names = buttonTitles + [PageBanner.closeTitle]
        return "'\(displayedText)' buttons \(names.joined(separator: ", ")) \(look)"
    }
}

/// A banner's button: its title (or a glyph) in the banner's ink, borderless, with a rounded wash under the pointer.
final class PageBannerButton: NSButton {
    private(set) var name = ""
    private var ink = NSColor.labelColor
    private var wash = NSColor.clear
    private var hovered = false { didSet { if hovered != oldValue { applyWash() } } }

    convenience init() {
        self.init(frame: .zero)
        isBordered = false
        bezelStyle = .regularSquare
        setButtonType(.momentaryChange)
        wantsLayer = true
        layer?.cornerRadius = CGFloat(PageBanner.buttonCorner)
        layer?.cornerCurve = .continuous
        focusRingType = .default
    }

    func setUp(name: String, symbol: String?, toolTip: String?) {
        self.name = name
        arcHelp = toolTip
        setAccessibilityLabel(name)
        if let symbol {
            image = NSImage(systemSymbolName: symbol, accessibilityDescription: name)?
                .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
            imagePosition = .imageOnly
            title = ""
        } else {
            image = nil
            imagePosition = .noImage
        }
        applyTitle()
    }

    func tint(_ ink: NSColor, wash: NSColor) {
        self.ink = ink
        self.wash = wash
        contentTintColor = ink
        applyTitle()
        applyWash()
    }

    var fittingWidth: CGFloat {
        guard imagePosition == .noImage else { return 22 }
        return ceil(attributedTitle.size().width) + 16
    }

    private func applyTitle() {
        guard imagePosition == .noImage else { return }
        attributedTitle = NSAttributedString(string: name, attributes: [
            .font: NSFont.systemFont(ofSize: CGFloat(PageBanner.textSize), weight: .semibold), .foregroundColor: ink,
        ])
    }

    private func applyWash() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = hovered ? wash.cgColor : NSColor.clear.cgColor
        CATransaction.commit()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); hovered = false }
}

/// The banner over a Little window an agent handed over to the person (UI audit D4): a PageBannerView reading "<agent> used
/// this page. Avoid entering passwords.", with Return to <agent>. Its ✕ hides it to a 4 pt amber rim across the top of
/// the page, which a click brings back: the warning can get out of the way but never goes. Why the page isn't isolated
/// (the agent's reason) is in its tooltip. It follows the window's Light or Dark look; it was one dark brown on both.
final class LittleHandoffBannerView: PageBannerView {
    var onReturn: (() -> Void)?

    init(agentName: String, reason: String?) {
        super.init(frame: .zero)
        toolTip = "\(agentName) controlled this page before handing it to you, and it isn't isolated from the agent"  // keeps AppKit's tooltip: a paragraph on the handoff
            + (reason.map { " (\($0))" } ?? "") + ". Avoid entering passwords here."
        show(symbol: "exclamationmark.shield", text: PageBanner.handoffText(agent: agentName), buttons: [
            Button(title: PageBanner.handoffButton(agent: agentName), run: { [weak self] in self?.onReturn?() }),
        ], state: .active)
        onClose = { [weak self] in self?.setHidden(true) }
        onExpand = { [weak self] in self?.setHidden(false) }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Hides it to its rim, or brings it back; the Little window lays the page out under it again.
    private func setHidden(_ hidden: Bool) {
        isCollapsed = hidden
        superview?.needsLayout = true
    }
}
