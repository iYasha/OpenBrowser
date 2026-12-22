import AppKit

/// What Arc's translate popover can do for the page (#310).
struct TranslateActions {
    var translate: (_ target: String?) -> Void = { _ in }
    var showOriginal: () -> Void = {}
    var neverTranslateSite: () -> Void = {}
    var languageSettings: () -> Void = {}
}

/// The translate popover (#310), under the translate button: once Arc's (Translation/TranslateBubblePopoverView, Arc
/// 1.17x, measured 10 Nov), now drawn to the toolbar popovers' one spec (PopoverSpec, UI audit C3): the plain popover
/// material, 236 wide with 12 pt in, a 30 pt round badge (`textformat.alt`) beside the 13 pt question, and two 32 pt
/// buttons 8 pt apart: Options, quiet (a menu: Choose Another Language ▸, Never Translate This Site | Language
/// Settings), and Translate in the accent (Use Original on a translated page, #942). Arc opens it only from its button.
@MainActor
final class TranslatePopover: NSObject, NSPopoverDelegate {
    private var popover: NSPopover?
    var isShown: Bool { popover?.isShown == true }
    /// The shown popover's buttons, for scenarios (openbrowser://debug?translate=…).
    private(set) weak var content: TranslatePopoverView?

    /// When a click outside closed the popover (event time): the same click on the button leaves
    /// it closed instead of opening it again.
    private var closingClick: TimeInterval?

    func toggle(relativeTo rect: NSRect, of view: NSView, state: PageTranslation, actions: TranslateActions) {
        if let p = popover, p.isShown { p.performClose(nil); return }
        if let t = closingClick, let now = NSApp.currentEvent?.timestamp, now - t < 1, NSApp.currentEvent?.type == .leftMouseUp {
            closingClick = nil
            return
        }
        closingClick = nil
        let p = NSPopover()
        p.behavior = .transient
        p.animates = true
        p.delegate = self
        p.appearance = NSAppearance(named: SystemAppearance.shared.isDark ? .darkAqua : .aqua)
        var acts = actions
        func closing(_ f: @escaping () -> Void) -> () -> Void { { [weak p] in p?.performClose(nil); f() } }
        acts.translate = { [weak p] target in p?.performClose(nil); actions.translate(target) }
        acts.showOriginal = closing(actions.showOriginal)
        acts.neverTranslateSite = closing(actions.neverTranslateSite)
        acts.languageSettings = closing(actions.languageSettings)
        let v = TranslatePopoverView(state: state, actions: acts)
        v.onCancel = { [weak p] in p?.performClose(nil) }
        let host = NSViewController()
        host.view = v
        host.preferredContentSize = v.frame.size
        p.contentViewController = host
        popover = p
        content = v
        p.show(relativeTo: rect, of: view, preferredEdge: .minY)
    }

    func close() { popover?.performClose(nil) }

    func popoverWillClose(_ notification: Notification) {
        if let e = NSApp.currentEvent, e.type == .leftMouseDown { closingClick = e.timestamp }
    }

    func popoverDidClose(_ notification: Notification) {
        popover = nil
        content = nil
    }
}

final class TranslatePopoverView: NSView {
    private let state: PageTranslation
    private let actions: TranslateActions
    private let badge = NSView()
    private let glyph = NSImageView()
    private let label = NSTextField(wrappingLabelWithString: "")
    var prompt: String { label.stringValue }
    let options: TranslatePopoverButton
    let primary: TranslatePopoverButton

    init(state: PageTranslation, actions: TranslateActions) {
        self.state = state
        self.actions = actions
        options = TranslatePopoverButton(title: L10n.tr("Options"), prominent: false)
        primary = TranslatePopoverButton(title: state.primaryButton, prominent: true)
        super.init(frame: NSRect(x: 0, y: 0, width: PopoverSpec.width, height: 96))
        badge.wantsLayer = true
        badge.layer?.cornerRadius = PopoverSpec.badge / 2
        glyph.image = NSImage(systemSymbolName: "textformat.alt", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        // Decoration: the question beside it says what the popover is for. VoiceOver read the symbol's own name
        // ("Text Formatting"), which it finds even without a description, from the image view's cell.
        glyph.cell?.setAccessibilityElement(false)
        badge.addSubview(glyph)
        label.stringValue = state.prompt
        label.font = .systemFont(ofSize: PopoverSpec.textSize)
        label.maximumNumberOfLines = 2
        for v in [badge, label, options, primary] as [NSView] { addSubview(v) }
        options.action = { [weak self] in self?.showOptions() }
        primary.action = { [weak self] in
            guard let self else { return }
            if self.state.translated { self.actions.showOriginal() } else { self.actions.translate(nil) }
        }
        setFrameSize(NSSize(width: PopoverSpec.width, height: rows().height))
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    /// The popover's own appearance (it follows macOS, as Arc's does), not the app's. No fill of its own: the popover's
    /// material shows, as the Site Control Center's does (#942).
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        let ink = TranslatePopoverButton.ink(for: self)
        badge.layer?.backgroundColor = ink.withAlphaComponent(0.08).cgColor
        glyph.contentTintColor = ink.withAlphaComponent(0.82)
        label.textColor = .labelColor
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        viewDidChangeEffectiveAppearance()
        if window != nil { PopoverKeys.takeKeys(self) }
    }

    private func rows() -> (badge: CGRect, text: CGRect, buttons: CGFloat, height: CGFloat) {
        let size = label.sizeThatFits(NSSize(width: PopoverSpec.textWidthBesideBadge, height: 40))
        let row = PopoverSpec.badgeRow(top: PopoverSpec.inset, textHeight: ceil(size.height))
        let buttons = PopoverSpec.inset + row.height + PopoverSpec.rowGap
        return (row.badge, row.text, buttons, buttons + PopoverSpec.buttonHeight + PopoverSpec.inset)
    }
    // MARK: Keyboard (F4): Return presses Translate (or Use Original), the raised button; Esc closes, as in a sheet.

    var onCancel: () -> Void = {}
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) {
        switch event.popoverKey {
        case .primary: _ = primary.accessibilityPerformPress()
        case .cancel: onCancel()
        case nil: super.keyDown(with: event)
        }
    }
    override func cancelOperation(_ sender: Any?) { onCancel() }

    override func layout() {
        super.layout()
        let r = rows()
        badge.frame = r.badge
        glyph.frame = badge.bounds
        label.frame = r.text
        let pair = PopoverSpec.pair(top: r.buttons)
        options.frame = pair.leading
        primary.frame = pair.trailing
    }

    /// For openbrowser://debug?popoverSpec=: the popover against PopoverSpec.
    var specReadout: String {
        "\(popoverFrameReadout) badge=\(Int(badge.frame.width)) text=\(Int(label.font?.pointSize ?? 0)) "
            + "buttons=\(options.specReadout),\(primary.specReadout)"
    }

    /// Arc's Options menu, under the button.
    func optionsMenu() -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        let choose = NSMenuItem(title: L10n.tr("Choose Another Language"), action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for code in state.otherLanguages {
            let item = BlockMenuItem(title: PageTranslation.name(of: code)) { [actions] in actions.translate(code) }
            sub.addItem(item)
        }
        choose.submenu = sub
        choose.isEnabled = !sub.items.isEmpty
        m.addItem(choose)
        m.addItem(BlockMenuItem(title: L10n.tr("Never Translate This Site")) { [actions] in actions.neverTranslateSite() })
        m.addItem(.separator())
        m.addItem(BlockMenuItem(title: L10n.tr("Language Settings")) { [actions] in actions.languageSettings() })
        return m
    }

    private func showOptions() {
        let m = optionsMenu()
        m.popUp(positioning: nil, at: NSPoint(x: 0, y: options.bounds.height + 4), in: options)
    }
}

/// The toolbar popovers' buttons (PopoverSpec, UI audit C3), in Translate, Notify Me and Reader's Aa: 32 pt tall with
/// 8 pt corners and a 13 pt semibold title. A quiet one is the ink at 7 % over the material; the prominent one, which
/// Return presses, is the accent with white words. Both lift 4 % under the pointer and 8 % pressed.
final class TranslatePopoverButton: NSView {
    var action: () -> Void = {}
    private let label = NSTextField(labelWithString: "")
    private let chevron = NSImageView()
    private let prominent: Bool
    private let isSymbol: Bool
    private var hovering = false { didSet { refresh() } }
    private var pressed = false { didSet { refresh() } }

    /// `menu`: a chevron after the title, for a button that opens a menu. `symbol`: a glyph instead of words.
    init(title: String, prominent: Bool, menu: Bool = false, symbol: String? = nil) {
        self.prominent = prominent
        isSymbol = symbol != nil
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = PopoverSpec.buttonRadius
        layer?.cornerCurve = .continuous
        label.stringValue = symbol == nil ? title : ""
        label.font = .systemFont(ofSize: PopoverSpec.buttonTextSize, weight: .semibold)
        label.alignment = .center
        addSubview(label)
        if let symbol {
            chevron.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 13, weight: .semibold))
        } else if menu {
            chevron.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 9, weight: .bold))
        }
        chevron.isHidden = chevron.image == nil
        chevron.setAccessibilityElement(false)
        addSubview(chevron)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    var title: String { isSymbol ? accessibilityLabel() ?? "" : label.stringValue }

    /// The words on the button; its accessibility label stays as it was made, for a menu button whose label is its job.
    func setTitle(_ title: String) { label.stringValue = title; needsLayout = true }

    /// White on the dark material, black on the light one.
    static func ink(for view: NSView) -> NSColor {
        view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .white : .black
    }

    /// The accent (PopoverSpec.accent).
    static let accent = NSColor(srgbRed: PopoverSpec.accent.r, green: PopoverSpec.accent.g, blue: PopoverSpec.accent.b, alpha: 1)

    private func refresh() {
        let ink = Self.ink(for: self)
        let lift = PopoverSpec.fill(0, hovering: hovering, pressed: pressed)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if prominent {
            label.textColor = .white
            chevron.contentTintColor = .white
            layer?.backgroundColor = (Self.accent.blended(withFraction: lift, of: .black) ?? Self.accent).cgColor
        } else {
            label.textColor = ink.withAlphaComponent(0.85)
            chevron.contentTintColor = ink.withAlphaComponent(0.6)
            layer?.backgroundColor = ink.withAlphaComponent(PopoverSpec.fill(PopoverSpec.quietFill, hovering: hovering, pressed: pressed)).cgColor
        }
        CATransaction.commit()
    }

    /// For openbrowser://debug?popoverSpec=: corner, height, and whether the button is the accent one.
    var specReadout: String {
        "r\(Int(layer?.cornerRadius ?? 0))/\(Int(bounds.height))\(prominent ? "a" : "")"
    }

    override func layout() {
        super.layout()
        let h = label.intrinsicContentSize.height
        if isSymbol {
            chevron.frame = bounds
            return
        }
        guard !chevron.isHidden else {
            label.frame = NSRect(x: 0, y: (bounds.height - h) / 2, width: bounds.width, height: h)
            return
        }
        // Title and chevron centred together, 5 pt apart.
        let tw = ceil(label.intrinsicContentSize.width), cw: CGFloat = 9, gap: CGFloat = 5
        let x = ((bounds.width - tw - gap - cw) / 2).rounded()
        label.frame = NSRect(x: x, y: (bounds.height - h) / 2, width: tw, height: h)
        chevron.frame = NSRect(x: x + tw + gap, y: 0, width: cw, height: bounds.height)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refresh()
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refresh()
    }
    /// A button that can't act now (Reader's A− at the smallest size): faded, and presses do nothing.
    var isEnabled = true {
        didSet {
            alphaValue = isEnabled ? 1 : 0.35
            setAccessibilityEnabled(isEnabled)
            if !isEnabled { hovering = false; pressed = false }
        }
    }

    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        action()
        return true
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovering = isEnabled }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseDown(with event: NSEvent) { pressed = isEnabled }
    override func mouseUp(with event: NSEvent) {
        pressed = false
        if isEnabled, bounds.contains(convert(event.locationInWindow, from: nil)) { action() }
    }
}

extension NSView {
    /// For openbrowser://debug?popoverSpec=: a toolbar popover's width, how far in its content starts and ends, and
    /// whether it paints a fill of its own over the popover's material (PopoverSpec).
    var popoverFrameReadout: String {
        let shown = subviews.filter { !$0.isHidden && $0.frame.width > 0 }
        let left = shown.map(\.frame.minX).min() ?? 0, right = bounds.width - (shown.map(\.frame.maxX).max() ?? bounds.width)
        let painted = (layer?.backgroundColor?.alpha ?? 0) > 0
        return "width=\(Int(bounds.width)) inset=\(Int(left.rounded()))/\(Int(right.rounded())) fill=\(painted ? "own" : "material")"
    }
}
