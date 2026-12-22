import AppKit
import WebKit

/// Reader on the Mac (#1202): the page's article alone (OpenBrowserCore ReaderArticle), over the page in its card, the
/// way the iPhone's Reader lies over its page. The page stays loaded underneath with its history and scroll; ⌥⌘R,
/// View ▸ Hide Reader, the ✕ or Escape go back to it. A web view of its own, with page scripts off, no storage and
/// a policy that loads nothing but pictures; a clicked link leaves Reader and opens in the tab (⌘-click: a new tab
/// behind). The Aa button holds the reading settings, one set for the whole app (ReaderSettings).
@MainActor
final class ReaderOverlayView: NSView, WKNavigationDelegate, WKUIDelegate {
    let tabID: UUID
    let article: ReaderArticle
    private(set) var settings: ReaderSettings
    /// What the web view shows: the article's own page.
    private let web: ReaderWebView
    private let buttons = NSView()
    private let aa: ReaderChromeButton
    private let close: ReaderChromeButton
    /// The first load is the article; anything after it is a link followed, which goes to the tab.
    private var loadedArticle = false
    /// A link was clicked: where, and whether in a new tab (⌘ or the middle button).
    var onLink: (URL, Bool) -> Void = { _, _ in }
    var onClose: () -> Void = {}
    /// The Aa menu changed a setting.
    var onSettings: (ReaderSettings) -> Void = { _ in }
    private var appearanceObservation: NSKeyValueObservation?
    private var popover: NSPopover?

    /// Every reader on screen, so a setting changed in one restyles them all.
    private static let live = NSHashTable<ReaderOverlayView>.weakObjects()

    init(tabID: UUID, article: ReaderArticle, settings: ReaderSettings) {
        self.tabID = tabID
        self.article = article
        self.settings = settings
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.websiteDataStore = .nonPersistent()
        web = ReaderWebView(frame: .zero, configuration: configuration)
        aa = ReaderChromeButton(symbol: "textformat.size", help: L10n.tr("Reader Settings"))
        close = ReaderChromeButton(symbol: "xmark", help: L10n.tr("Hide Reader (⌥⌘R)"))
        super.init(frame: .zero)
        wantsLayer = true
        web.navigationDelegate = self
        web.uiDelegate = self
        web.setValue(false, forKey: "drawsBackground")
        web.setAccessibilityIdentifier("reader")
        web.onEscape = { [weak self] in self?.onClose() }
        addSubview(web)
        buttons.wantsLayer = true
        buttons.addSubview(aa)
        buttons.addSubview(close)
        addSubview(buttons)
        aa.action = { [weak self] in self?.showSettings() }
        close.action = { [weak self] in self?.onClose() }
        // Room above the title for the buttons, which stay at the top right.
        web.loadHTMLString(article.page(settings: settings, top: 56), baseURL: nil)
        Self.live.add(self)
        refreshAppearance()
        appearanceObservation = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.refreshAppearance() }
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(L10n.tr("Reader"))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// A press here is never a window drag, as on the page it covers.
    override var mouseDownCanMoveWindow: Bool { false }

    override func layout() {
        super.layout()
        web.frame = bounds
        let size: CGFloat = 28, gap: CGFloat = 4, inset: CGFloat = 12
        let width = size * 2 + gap
        buttons.frame = NSRect(x: bounds.width - width - inset, y: bounds.height - size - inset, width: width, height: size)
        aa.frame = NSRect(x: 0, y: 0, width: size, height: size)
        close.frame = NSRect(x: size + gap, y: 0, width: size, height: size)
    }

    /// Keys go to the article: arrows, space and Page Down scroll it.
    func focus() {
        window?.makeFirstResponder(web)
    }

    var hasKeys: Bool { window?.firstResponder === web || (window?.firstResponder as? NSView)?.isDescendant(of: web) == true }

    // MARK: Settings

    /// A setting changed (here or in another reader): the page takes it in place, keeping its scroll.
    func apply(_ settings: ReaderSettings) {
        guard settings != self.settings else { return }
        self.settings = settings
        web.evaluateJavaScript(ReaderArticle.restyleScript(settings)) { _, _ in }
        refreshAppearance()
        (popover?.contentViewController as? ReaderSettingsController)?.show(settings)
    }

    static func applyEverywhere(_ settings: ReaderSettings) {
        for reader in live.allObjects { reader.apply(settings) }
    }

    /// Automatic follows the appearance pages get (the app's, which View ▸ Appearance can fix); the view's ground
    /// takes the theme's, so nothing white shows before the page paints.
    private func refreshAppearance() {
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let shown: Bool
        switch settings.theme {
        case .automatic: shown = dark
        case .light, .sepia: shown = false
        case .dark: shown = true
        }
        appearance = NSAppearance(named: shown ? .darkAqua : .aqua)
        layer?.backgroundColor = NSColor(hex: settings.colors(dark: dark).ground).cgColor
        for b in [aa, close] { b.tint = NSColor(hex: settings.colors(dark: dark).dim) }
    }

    private func showSettings() {
        if let popover, popover.isShown { popover.close(); return }
        let controller = ReaderSettingsController(settings: settings) { [weak self] s in self?.onSettings(s) }
        let p = NSPopover()
        p.behavior = .transient
        p.contentViewController = controller
        p.show(relativeTo: aa.bounds, of: aa, preferredEdge: .minY)
        popover = p
    }

    /// The Aa menu, for checks without the pointer (openbrowser://debug?readerSettings=).
    var settingsShown: Bool { popover?.isShown == true }

    /// openbrowser://debug?popoverSpec=readerAa: the Aa menu opened as its button opens it, and once shown, it against
    /// PopoverSpec.
    func debugSettingsPopover(_ done: @escaping (String) -> Void) {
        if !settingsShown { showSettings() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self, self.settingsShown, let c = self.popover?.contentViewController as? ReaderSettingsController else { return done("none") }
            done(c.specReadout)
        }
    }

    // MARK: Reading the page, for openbrowser://debug

    func evaluate(_ script: String, completion: @escaping (String) -> Void) {
        web.evaluateJavaScript(script) { value, error in
            completion(error.map { "error: \($0.localizedDescription)" } ?? value.map { "\($0)" } ?? "nil")
        }
    }

    // MARK: Links

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        if !loadedArticle, action.navigationType == .other, action.request.url?.absoluteString == "about:blank" {
            return decisionHandler(.allow)
        }
        // Only the article's own page loads in here: a link goes to the tab, and nothing else navigates.
        if let url = action.request.url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
            let newTab = action.modifierFlags.contains(.command) || action.buttonNumber == 2
            onLink(url, newTab)
        }
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loadedArticle = true
    }

    /// The link menu's Open Link in New Window: a new tab behind, as ⌘-click.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") { onLink(url, true) }
        return nil
    }
}

/// The reader's web view: Escape leaves Reader, as it leaves full screen.
final class ReaderWebView: WKWebView {
    var onEscape: () -> Void = {}

    override func cancelOperation(_ sender: Any?) { onEscape() }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53, event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty { return onEscape() }
        super.keyDown(with: event)
    }
}

/// The Aa and ✕ buttons at the reader's top right: a glyph on a round fill that shows under the pointer.
final class ReaderChromeButton: NSView {
    private let image = NSImageView()
    private var hovering = false { didSet { refresh() } }
    var action: () -> Void = {}
    var tint: NSColor = .secondaryLabelColor { didSet { refresh() } }

    init(symbol: String, help: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = DesignScale.Radius.pill(height: 28)
        arcHelp = help
        image.image = NSImage(systemSymbolName: symbol, accessibilityDescription: help)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        image.imageScaling = .scaleNone
        addSubview(image)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(help)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var mouseDownCanMoveWindow: Bool { false }
    override func layout() { super.layout(); image.frame = bounds }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { action() }
    }
    override func accessibilityPerformPress() -> Bool { action(); return true }

    private func refresh() {
        image.contentTintColor = tint
        layer?.backgroundColor = tint.withAlphaComponent(hovering ? 0.16 : 0).cgColor
    }
}

/// The Aa menu: font, text size, column width and the light, sepia or dark page, one of the toolbar popovers
/// (PopoverSpec, UI audit C3): 236 wide with 12 pt in, each setting a small name over full-width segments 32 pt tall,
/// A− and A+ either side of the size, and the page's themes as swatches, the chosen one ringed. It was stock segmented
/// controls of three widths and rounded-bezel buttons, ≈296 wide with ragged right edges.
@MainActor
final class ReaderSettingsController: NSViewController {
    private var settings: ReaderSettings
    private let changed: (ReaderSettings) -> Void
    private let font = PopoverSegments(titles: ReaderSettings.Font.allCases.map(\.title))
    private let smaller = TranslatePopoverButton(title: "Smaller Text", prominent: false, symbol: "textformat.size.smaller")
    private let larger = TranslatePopoverButton(title: "Larger Text", prominent: false, symbol: "textformat.size.larger")
    private let sizeLabel = NSTextField(labelWithString: "")
    private let width = PopoverSegments(titles: ReaderSettings.Width.allCases.map(\.title))
    private let theme = PopoverSwatches(ReaderSettings.Theme.allCases.map { ($0.title, ReaderSettingsController.swatch($0)) })

    init(settings: ReaderSettings, changed: @escaping (ReaderSettings) -> Void) {
        self.settings = settings
        self.changed = changed
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func loadView() {
        font.onPick = { [weak self] i in self?.pick { $0.font = ReaderSettings.Font.allCases[i] } }
        width.onPick = { [weak self] i in self?.pick { $0.width = ReaderSettings.Width.allCases[i] } }
        theme.onPick = { [weak self] i in self?.pick { $0.theme = ReaderSettings.Theme.allCases[i] } }
        smaller.action = { [weak self] in self.map { $0.change($0.settings.smaller()) } }
        larger.action = { [weak self] in self.map { $0.change($0.settings.larger()) } }
        sizeLabel.alignment = .center
        sizeLabel.font = .monospacedDigitSystemFont(ofSize: PopoverSpec.textSize, weight: .regular)
        let size = NSView()
        for v in [smaller, sizeLabel, larger] { size.addSubview(v) }
        view = ReaderSettingsView(rows: [("Font", font), ("Text size", size), ("Width", width), ("Page", theme)]) { [weak self] in
            guard let self else { return }
            let w = PopoverSpec.contentWidth, b = PopoverSpec.buttonHeight
            self.smaller.frame = NSRect(x: 0, y: 0, width: b, height: b)
            self.larger.frame = NSRect(x: w - b, y: 0, width: b, height: b)
            let h = ceil(self.sizeLabel.intrinsicContentSize.height)
            self.sizeLabel.frame = NSRect(x: b, y: ((b - h) / 2).rounded(), width: w - 2 * b, height: h)
        }
        show(settings)
    }

    func show(_ settings: ReaderSettings) {
        self.settings = settings
        guard isViewLoaded else { return }
        font.selected = ReaderSettings.Font.allCases.firstIndex(of: settings.font) ?? 0
        width.selected = ReaderSettings.Width.allCases.firstIndex(of: settings.width) ?? 1
        theme.selected = ReaderSettings.Theme.allCases.firstIndex(of: settings.theme) ?? 0
        sizeLabel.stringValue = L10n.tr("\(Int(settings.shownSize)) pt")
        smaller.isEnabled = settings.canShrink
        larger.isEnabled = settings.canGrow
    }

    private func change(_ new: ReaderSettings) {
        show(new)
        changed(new)
    }

    private func pick(_ edit: (inout ReaderSettings) -> Void) {
        var s = settings
        edit(&s)
        change(s)
    }

    /// For openbrowser://debug?popoverSpec=: the popover against PopoverSpec.
    var specReadout: String {
        "\(view.popoverFrameReadout) segments=\(Int(font.frame.width))x\(Int(font.frame.height))r\(Int(font.layer?.cornerRadius ?? 0)),"
            + "\(Int(width.frame.width))x\(Int(width.frame.height)) swatches=\(theme.count) ring=\(theme.selected) "
            + "buttons=\(smaller.specReadout),\(larger.specReadout)"
    }

    /// A dot in the theme's ground (Automatic: half light, half dark), edged so a light one shows on a light popover.
    static func swatch(_ theme: ReaderSettings.Theme) -> NSImage {
        let light = NSColor(hex: ReaderSettings.lightColors.ground), dark = NSColor(hex: ReaderSettings.darkColors.ground)
        let side = PopoverSpec.swatch
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let dot = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
            switch theme {
            case .automatic:
                light.setFill(); dot.fill()
                NSGraphicsContext.saveGraphicsState()
                dot.addClip()
                dark.setFill()
                NSRect(x: rect.midX, y: rect.minY, width: rect.width / 2, height: rect.height).fill()
                NSGraphicsContext.restoreGraphicsState()
            case .light: light.setFill(); dot.fill()
            case .sepia: NSColor(hex: ReaderSettings.sepiaColors.ground).setFill(); dot.fill()
            case .dark: dark.setFill(); dot.fill()
            }
            NSColor(white: 0.5, alpha: 0.4).setStroke()
            dot.lineWidth = 1
            dot.stroke()
            return true
        }
    }
}

/// The Aa popover's body: each setting's name over its control, 12 pt in, sized to its rows.
private final class ReaderSettingsView: NSView {
    private let rows: [(label: NSTextField, control: NSView)]
    private let arrange: () -> Void

    init(rows: [(String, NSView)], arrange: @escaping () -> Void) {
        self.rows = rows.map { title, control in
            let label = NSTextField(labelWithString: title)
            label.font = .systemFont(ofSize: PopoverSpec.labelSize, weight: .medium)
            label.textColor = .secondaryLabelColor
            return (label, control)
        }
        self.arrange = arrange
        super.init(frame: .zero)
        for row in self.rows { addSubview(row.label); addSubview(row.control) }
        setFrameSize(NSSize(width: PopoverSpec.width, height: place(apply: false)))
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    private static func height(of control: NSView) -> CGFloat {
        control is PopoverSwatches ? PopoverSpec.swatchRowHeight : PopoverSpec.segmentHeight
    }

    /// Lays the rows out top down and returns the height they take.
    @discardableResult private func place(apply: Bool) -> CGFloat {
        var y = PopoverSpec.inset
        for (i, row) in rows.enumerated() {
            let lh = ceil(row.label.intrinsicContentSize.height)
            if apply { row.label.frame = NSRect(x: PopoverSpec.inset, y: y, width: PopoverSpec.contentWidth, height: lh) }
            y += lh + PopoverSpec.labelGap
            let ch = Self.height(of: row.control)
            if apply { row.control.frame = NSRect(x: PopoverSpec.inset, y: y, width: PopoverSpec.contentWidth, height: ch) }
            y += ch + (i == rows.count - 1 ? 0 : PopoverSpec.rowGap + 2)
        }
        return y + PopoverSpec.inset
    }

    override func layout() {
        super.layout()
        place(apply: true)
        arrange()
    }
}

/// Full-width segmented choices in a toolbar popover (PopoverSpec): a quiet track with 8 pt corners, its cells equal,
/// the chosen one raised. Each cell is a radio button for VoiceOver.
final class PopoverSegments: NSView {
    var onPick: (Int) -> Void = { _ in }
    var selected = 0 { didSet { refresh() } }
    private let cells: [Cell]
    private let knob = NSView()

    private final class Cell: NSView {
        let label: NSTextField
        var press: () -> Void = {}
        init(title: String) {
            label = NSTextField(labelWithString: title)
            super.init(frame: .zero)
            label.font = .systemFont(ofSize: DesignScale.Text.footnote, weight: .medium)
            label.alignment = .center
            addSubview(label)
            setAccessibilityElement(true)
            setAccessibilityRole(.radioButton)
            setAccessibilityLabel(title)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layout() {
            super.layout()
            let h = ceil(label.intrinsicContentSize.height)
            label.frame = NSRect(x: 0, y: ((bounds.height - h) / 2).rounded(), width: bounds.width, height: h)
        }
        override func accessibilityPerformPress() -> Bool { press(); return true }
    }

    init(titles: [String]) {
        cells = titles.map(Cell.init(title:))
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = PopoverSpec.segmentRadius
        layer?.cornerCurve = .continuous
        knob.wantsLayer = true
        knob.layer?.cornerRadius = PopoverSpec.knobRadius
        knob.layer?.cornerCurve = .continuous
        knob.layer?.shadowColor = NSColor.black.cgColor
        knob.layer?.shadowOpacity = 0.12
        knob.layer?.shadowRadius = 1.5
        knob.layer?.shadowOffset = CGSize(width: 0, height: -1)
        addSubview(knob)
        for (i, c) in cells.enumerated() {
            c.press = { [weak self] in self?.choose(i) }
            addSubview(c)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.radioGroup)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    private func choose(_ i: Int) {
        guard i != selected else { return }
        selected = i
        onPick(i)
    }

    override func layout() {
        super.layout()
        for (c, r) in zip(cells, PopoverSpec.segments(cells.count)) { c.frame = r }
        refresh()
    }

    private func refresh() {
        let dark = TranslatePopoverButton.ink(for: self) == .white
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = TranslatePopoverButton.ink(for: self).withAlphaComponent(0.06).cgColor
        knob.layer?.backgroundColor = (dark ? NSColor(white: 1, alpha: 0.2) : .white).cgColor
        if cells.indices.contains(selected) { knob.frame = cells[selected].frame }
        CATransaction.commit()
        for (i, c) in cells.enumerated() {
            c.label.textColor = i == selected ? .labelColor : .secondaryLabelColor
            c.setAccessibilityValue(i == selected ? 1 : 0)
        }
    }

    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); refresh() }

    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if let i = cells.firstIndex(where: { $0.frame.contains(p) }) { choose(i) }
    }
}

/// A row of colour swatches in a toolbar popover (PopoverSpec): 22 pt dots, the chosen one ringed in the accent. Each
/// is a radio button for VoiceOver, named for what it chooses.
final class PopoverSwatches: NSView {
    var onPick: (Int) -> Void = { _ in }
    var selected = 0 { didSet { needsLayout = true } }
    var count: Int { dots.count }
    private let dots: [Dot]
    private let ring = CALayer()

    private final class Dot: NSImageView {
        var press: () -> Void = {}
        override func accessibilityPerformPress() -> Bool { press(); return true }
    }

    init(_ swatches: [(title: String, image: NSImage)]) {
        dots = swatches.map { s in
            let d = Dot()
            d.image = s.image
            d.imageScaling = .scaleNone
            d.setAccessibilityElement(true)
            d.setAccessibilityRole(.radioButton)
            d.setAccessibilityLabel(s.title)
            d.toolTip = s.title
            return d
        }
        super.init(frame: .zero)
        wantsLayer = true
        ring.borderWidth = PopoverSpec.ringWidth
        ring.borderColor = TranslatePopoverButton.accent.cgColor
        ring.cornerRadius = PopoverSpec.ringRadius
        layer?.addSublayer(ring)
        for (i, d) in dots.enumerated() {
            d.press = { [weak self] in self?.choose(i) }
            addSubview(d)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.radioGroup)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    private func choose(_ i: Int) {
        guard i != selected else { return }
        selected = i
        onPick(i)
    }

    override func layout() {
        super.layout()
        for (d, r) in zip(dots, PopoverSpec.swatches(dots.count)) { d.frame = r }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if dots.indices.contains(selected) { ring.frame = PopoverSpec.ring(around: dots[selected].frame) }
        CATransaction.commit()
        for (i, d) in dots.enumerated() { d.setAccessibilityValue(i == selected ? 1 : 0) }
    }

    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if let i = dots.firstIndex(where: { $0.frame.insetBy(dx: -4, dy: -4).contains(p) }) { choose(i) }
    }
}
