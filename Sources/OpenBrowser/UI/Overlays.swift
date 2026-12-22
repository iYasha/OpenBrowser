import AppKit
import Observation

/// Overlay state shown on top of the web content: link status, find bar.
@MainActor
@Observable
final class OverlayState {
    /// The link under the pointer, "" for none.
    var status = "" {
        didSet {
            guard status != oldValue else { return }
            linkChanged()
        }
    }
    /// The link preview shows the whole address: the pointer has stayed on the link `LinkPreview.expandDelay`
    /// (LinkPreviewExpansion), as Arc's grows past its usual width. Until then it is cut in the middle.
    private(set) var statusExpanded = false
    /// Whether the preview cuts the address short (StatusBubbleView): only then does it grow.
    @ObservationIgnored var statusCut: () -> Bool = { true }
    /// The preview grew: its owner widens the strip it sits in (StatusBubbleStrip, `expanded`).
    @ObservationIgnored var onStatusExpand: (() -> Void)?
    @ObservationIgnored private var expansion = LinkPreviewExpansion()
    @ObservationIgnored private var expandWork: DispatchWorkItem?
    var findVisible = false
    var findQuery = "" {
        didSet {
            guard findQuery != oldValue else { return }
            findMatchCount = nil
            findActiveMatch = 0
            findFinal = false
            onFindQueryChange?(findQuery)
        }
    }
    /// Synchronous, so Return cannot use a previous query while Observation is pending.
    var onFindQueryChange: ((String) -> Void)?
    var findFocusToken = 0
    /// Find in page results ("2/7" in the bar); nil until the page answers.
    var findMatchCount: Int?
    var findActiveMatch = 0
    /// The page's last answer for these words is in: a count of none is then proof Return may ask (AskOnPageBar).
    var findFinal = false

    /// The preview has gone off screen (StatusBubbleView, LinkPreviewFade): the next link shows cut short first.
    func statusGone() {
        expandWork?.cancel()
        expandWork = nil
        expansion.gone()
        if statusExpanded { statusExpanded = false }
    }

    /// Another link: the address is cut short again, and a link the pointer stays on grows after the wait. None: the wait
    /// ends, and the preview stays as it is while it goes.
    private func linkChanged() {
        expandWork?.cancel()
        expandWork = nil
        let waits = expansion.linkChanged(to: status)
        if statusExpanded != expansion.expanded { statusExpanded = expansion.expanded }
        guard waits else { return }
        let link = status
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.expansion.waitEnded(for: link, cut: self.statusCut()) else { return }
                self.expandWork = nil
                self.statusExpanded = true
                self.onStatusExpand?()
            }
        }
        expandWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + LinkPreview.expandDelay, execute: work)
    }
}

/// The link under the pointer, bottom left over the page, as Arc's link preview (#689): a dark
/// capsule in the space's colour (LinkPreview.fill, #1771) with the address in dim 12 pt text, and while ⇧, ⌥ or ⌘ is held what a click will do
/// ("Open <address> in Peek"), the address bright (LinkPreview). It comes and goes as Chrome's status bubble does
/// (LinkPreviewFade, #1811): up once the pointer rests on a link, kept up across short gaps between links, faded in and out.
final class StatusBubbleView: NSView {
    /// Measured on the reporter's Arc screenshots (2x): 24 pt tall, 1 pt border at white 20 % on
    /// black, 12 pt medium text 10 pt in from each end, dim text at 175/255 and the address white.
    static let height: CGFloat = 24
    static let padding: CGFloat = 10
    static let font = NSFont.systemFont(ofSize: 12, weight: .medium)
    /// Opaque: the capsule is opaque, and white at 69 % drew twice came out at 230.
    static let dim = NSColor(srgbRed: 175.0 / 255, green: 175.0 / 255, blue: 175.0 / 255, alpha: 1)
    static let bright = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)

    private let overlay: OverlayState
    private let bubble = NSView()
    private let label = NSTextField.sidebarLabel(size: 12, weight: .medium)
    /// Settings ▸ Links' Shift-click Peek for this window's pages; false in incognito (no Peek).
    var peekOnShiftClick: () -> Bool = { true }
    /// Settings ▸ Links ▸ "⌥⇧-click opens tab in group" takes a ⌥⇧-click in the page shown.
    var optionShiftOpensTab: () -> Bool = { false }
    /// Whether a ⌘⌥-click here opens a Little Window (Settings ▸ Links, LittleWindowTrigger), which the preview then names (#1771).
    var optionCommandOpensLittleWindow: () -> Bool = { false }
    /// The focused space's colour (its accent or first colour), which the capsule is a dark shade of (#1771).
    var themeColor: () -> String? = { nil }
    /// Where the link is, so the words follow what a click does there (#1771): a Peek's or a Little Window's preview names
    /// other clicks than a tab's.
    var surface: () -> LinkPreview.Surface = { .tab }
    /// The window shows the preview's strip while it is on screen and takes it away once it has gone (#1811).
    var onScreenChanged: (Bool) -> Void = { _ in }
    private var fill = LinkPreview.fill(themeColor: nil)
    /// When it comes and goes (#1811), and the address it shows: the last link's, kept while it waits to go and fades out.
    private var fade = LinkPreviewFade()
    private var shownStatus = ""
    /// What the window was last told: `fade` has already moved on when `run` gets its step.
    private var reportedOnScreen = false
    private var pendingWait: DispatchWorkItem?
    /// A fade's end counts only if no other fade or hide came after it.
    private var fadeGeneration = 0
    private var modifiers: NSEvent.ModifierFlags = []
    private var flagsMonitor: Any?
    private(set) var text = LinkPreview.Text(lead: "", emphasis: "", trail: "")

    init(overlay: OverlayState) {
        self.overlay = overlay
        super.init(frame: .zero)
        bubble.wantsLayer = true
        bubble.layer?.backgroundColor = NSColor(srgbRed: fill.r, green: fill.g, blue: fill.b, alpha: 1).cgColor
        bubble.layer?.cornerRadius = Self.height / 2
        bubble.layer?.cornerCurve = .continuous
        bubble.layer?.borderWidth = 1
        bubble.layer?.borderColor = NSColor(white: 1, alpha: 0.2).cgColor
        label.lineBreakMode = .byTruncatingMiddle
        addSubview(bubble)
        addSubview(label)
        alphaValue = 0
        overlay.statusCut = { [weak self] in
            guard let self else { return false }
            self.layoutSubtreeIfNeeded()
            return self.cutsText
        }
        observe()
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit {
        if let flagsMonitor { NSEvent.removeMonitor(flagsMonitor) }
        pendingWait?.cancel()
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func observe() {
        let status = withObservationTracking { overlay.status } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        // The keys held as the pointer comes onto a link, then each change while it is shown.
        if !status.isEmpty, flagsMonitor == nil {
            modifiers = NSEvent.modifierFlags
            flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] e in
                self?.modifiers = e.modifierFlags
                self?.render()
                return e
            }
        } else if status.isEmpty, let monitor = flagsMonitor {
            NSEvent.removeMonitor(monitor)
            flagsMonitor = nil
        }
        let now = ProcessInfo.processInfo.systemUptime
        if status.isEmpty {
            run(fade.hide(at: now))
        } else {
            shownStatus = status
            render()
            run(fade.show(at: now))
        }
    }

    /// Does what LinkPreviewFade answers, and tells the window when the preview comes on screen and when it has gone.
    private func run(_ step: LinkPreviewFade.Step) {
        // On screen from the fade in's start: the window shows the strip before the fade runs in it.
        if fade.isOnScreen, !reportedOnScreen {
            reportedOnScreen = true
            appeared += 1
            onScreenChanged(true)
        }
        switch step {
        case .nothing:
            break
        case .wait(let seconds):
            pendingWait?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.run(self.fade.waitEnded(at: ProcessInfo.processInfo.systemUptime))
            }
            pendingWait = work
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
        case .cancelWait:
            pendingWait?.cancel()
            pendingWait = nil
        case .fade(let to, let over):
            pendingWait?.cancel()
            pendingWait = nil
            fadeGeneration += 1
            let generation = fadeGeneration
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = over
                ctx.timingFunction = CAMediaTimingFunction(name: .linear)
                animator().alphaValue = CGFloat(to)
            }, completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, generation == self.fadeGeneration else { return }
                    self.run(self.fade.fadeEnded())
                }
            })
        case .hide:
            pendingWait?.cancel()
            pendingWait = nil
            fadeGeneration += 1
            alphaValue = 0
        }
        if !fade.isOnScreen, reportedOnScreen {
            reportedOnScreen = false
            hid += 1
            overlay.statusGone()
            onScreenChanged(false)
        }
    }

    private func render() {
        let status = shownStatus
        text = LinkPreview.text(status, modifiers: modifiers.rawValue, surface: surface(), peekOnShiftClick: peekOnShiftClick(),
                                optionShiftOpensTab: optionShiftOpensTab(), optionCommandOpensLittleWindow: optionCommandOpensLittleWindow())
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingMiddle
        let shown = NSMutableAttributedString()
        for (part, color) in [(text.lead, Self.dim), (text.emphasis, Self.bright), (text.trail, Self.dim)] where !part.isEmpty {
            shown.append(NSAttributedString(string: part, attributes: [.font: Self.font, .foregroundColor: color, .paragraphStyle: paragraph]))
        }
        label.attributedStringValue = shown
        if !status.isEmpty {
            fill = LinkPreview.fill(themeColor: themeColor())
            bubble.layer?.backgroundColor = NSColor(srgbRed: fill.r, green: fill.g, blue: fill.b, alpha: 1).cgColor
        }
        needsLayout = true
    }

    /// Its strip widened to show the whole address, or narrowed again: the capsule fits the new width.
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let s = label.attributedStringValue.size()
        let w = min(ceil(s.width) + 2 * Self.padding, max(0, bounds.width - 12))
        let h = Self.height
        bubble.frame = NSRect(x: 6, y: 6, width: w, height: h)
        let th = ceil(s.height)
        label.frame = NSRect(x: 6 + Self.padding - SidebarText.inset, y: 6 + (h - th) / 2,
                             width: max(0, w - 2 * Self.padding) + 2 * SidebarText.inset, height: th)
    }

    /// For scenarios (#1811): how often the preview came on screen and went since `resetCounts`.
    private var appeared = 0, hid = 0
    func resetCounts() { appeared = 0; hid = 0 }
    func sweepReadout(_ label: String) -> String {
        "OpenBrowser link preview sweep \(label): appeared=\(appeared) hid=\(hid) shown=\(fade.isOnScreen ? "yes" : "no")"
    }

    /// Whether the capsule cuts its text short: the text is wider than the room the capsule gives it.
    private var cutsText: Bool {
        label.attributedStringValue.size().width.rounded(.up) > label.frame.width - 2 * SidebarText.inset
    }

    /// For scenarios: whether the preview shows the whole address yet (LinkPreviewExpansion), whether its capsule cuts
    /// the text short, and the capsule's width.
    func sizeReadout(_ label: String) -> String {
        "OpenBrowser link preview size \(label): expanded=\(overlay.statusExpanded ? "yes" : "no") cut=\(cutsText ? "yes" : "no")"
            + " width=\(Int(bubble.frame.width.rounded()))"
    }

    /// For scenarios (#689): what the preview shows, its parts and its capsule.
    func readout(_ label: String) -> String {
        let shown = fade.isOnScreen && !shownStatus.isEmpty
        return "OpenBrowser link preview \(label): shown=\(shown ? "yes" : "no") text=\(text.string) bright=\(text.emphasis.isEmpty ? "-" : text.emphasis)"
            + " height=\(Int(bubble.frame.height)) radius=\(Int(bubble.layer?.cornerRadius ?? 0)) fill=\(String(format: "#%02X%02X%02X", Int((fill.r * 255).rounded()), Int((fill.g * 255).rounded()), Int((fill.b * 255).rounded())))"
    }
}

/// Find in page, top trailing over the page, as Arc's (FindBarLayout, #1812): glyph, field, then "2/7" with ↑ ↓ while
/// the page has matches or red "NOT FOUND" while it has none, and the ✕. A card over the page as the others are
/// (OverPageCard, UI audit C3): 12 pt corners and a 1 pt hairline at 10 % (Arc's was 10 pt with none), one shadow.
/// Where Ask on Page is offered (#393, a Peek's #1097) it is still this bar (AskOnPageBar): words the page doesn't have
/// widen it and put "Ask ↩" where NOT FOUND would be, Return asks, and the answer opens under the row.
final class FindBarView: NSView, NSTextFieldDelegate {
    private let overlay: OverlayState
    private let onFind: (String, Bool) -> Void   // query, forward
    private let onClose: () -> Void
    weak var ask: AskOnPageController? {
        didSet {
            guard ask !== oldValue else { return }
            oldValue?.view.removeFromSuperview()
            if let ask { addSubview(ask.view, positioned: .above, relativeTo: card) }
            observe()
        }
    }
    private let card = MaterialCardView(radius: OverPageCard.radius)
    private let shade = CardShadowLayer()
    private let glyph = NSImageView()
    private let field = NSTextField()
    private let count = NSTextField.sidebarLabel(size: 12)
    private let notFound = NSTextField.sidebarLabel(size: 10)
    private let pill = AskPillButton()
    private var trailing = FindBarLayout.Trailing.nothing
    /// ↑, ↓, ✕.
    private var buttons: [FindBarButton] = []
    private var lastFocusToken = 0
    private var wasVisible = false
    /// The observation now armed: one set before `ask` stops when `ask` re-arms it.
    private var observation = 0

    init(overlay: OverlayState, onFind: @escaping (String, Bool) -> Void, onClose: @escaping () -> Void) {
        self.overlay = overlay
        self.onFind = onFind
        self.onClose = onClose
        super.init(frame: .zero)
        // The card casts a soft shadow onto the page (the panel's own shadow where it has one).
        wantsLayer = true
        layer?.addSublayer(shade)
        addSubview(card)
        glyph.image = SidebarSymbols.addressImage("magnifyingglass", size: 13)
        glyph.contentTintColor = .secondaryLabelColor
        glyph.imageScaling = .scaleNone
        addSubview(glyph)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 13)
        field.placeholderString = FindBarLayout.placeholder
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.delegate = self
        addSubview(field)
        // Arc's "1/27": bright, semibold, 12 pt; its "NOT FOUND": red capitals, 10 pt, spaced a little.
        count.font = .systemFont(ofSize: 12, weight: .semibold)
        count.textColor = .labelColor
        addSubview(count)
        notFound.attributedStringValue = NSAttributedString(string: FindBarLayout.notFound, attributes: [
            .font: NSFont.systemFont(ofSize: 10, weight: .medium), .kern: 0.6, .foregroundColor: Self.notFoundColor])
        addSubview(notFound)
        // Arc's ✕ is a 10 pt cross with a semibold stroke (Arc 1.176.1); its ↑ ↓ arrows are drawn (FindBarLayout.Arrow, #1812).
        pill.onPress = { [weak self] in self?.askingController?.submit(shift: false) }
        addSubview(pill)
        for (symbol, label, weight, run) in [("arrow.up", L10n.tr("Previous"), NSFont.Weight.medium, { [weak self] in self?.step(forward: false) }),
                                             ("arrow.down", L10n.tr("Next"), .medium, { [weak self] in self?.step(forward: true) }),
                                             ("xmark", L10n.tr("Close"), .semibold, { [weak self] in self?.onClose() })] as [(String, String, NSFont.Weight, () -> Void)] {
            let b = FindBarButton(symbol: symbol, label: label, weight: weight, onPress: run)
            if symbol != "xmark" { b.image = Self.arrowImage(up: symbol == "arrow.up") }
            buttons.append(b)
            addSubview(b)
        }
        observe()
    }

    required init?(coder: NSCoder) { fatalError() }

    /// The controller while it can ask from this bar: the setting on and the model ready.
    private var askingController: AskOnPageController? { ask?.state.enabled == true ? ask : nil }

    private func observe() {
        observation += 1
        let generation = observation
        let (visible, query, matches, active, token, _, bar, tone) = withObservationTracking {
            (overlay.findVisible, overlay.findQuery, overlay.findMatchCount, overlay.findActiveMatch, overlay.findFocusToken,
             overlay.findFinal, ask?.bar, ask?.state.tone.button)
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.observation == generation else { return }
                self.observe()
            }
        }
        let offered = bar?.offered == true
        for v in subviews where v !== ask?.view { v.isHidden = !visible }
        ask?.view.isHidden = !visible || !offered
        if field.stringValue != query { field.stringValue = query }
        field.placeholderString = bar.map { AskOnPagePolicy.placeholder(canAsk: $0.canAsk, inConversation: $0.inConversation) }
            ?? FindBarLayout.placeholder
        let shown = AskOnPageBar.trailing(query: query, matches: matches, active: active, asks: bar?.asks == true)
        trailing = shown.find
        if case .matches(let text) = trailing { count.stringValue = text } else { count.stringValue = "" }
        count.isHidden = !visible || count.stringValue.isEmpty
        notFound.isHidden = !visible || trailing != .notFound
        pill.isHidden = !visible || !shown.pill
        if let tone { pill.fill = NSColor(srgbRed: tone.r, green: tone.g, blue: tone.b, alpha: 1) }
        for b in buttons.dropLast() { b.isHidden = !visible || !trailing.showsArrows }
        if let bar, let ask { ask.barChanged(asks: bar.asks) }
        if visible, !isHidden, (!wasVisible && !inBrowserWindow) || token != lastFocusToken { window?.makeFirstResponder(field) }
        wasVisible = visible
        lastFocusToken = token
        needsLayout = true
    }

    /// Drawn in the browser window (FindBarPanel.draw): the page has its keys there too, so the field takes them only when
    /// Find asks, not as the bar comes back with its tab.
    private var inBrowserWindow: Bool { PeekInWindowHost.around(self) != nil }

    /// The field takes the keys now, not a turn later as the observation does: a letter typed right after ⌘F would go to
    /// the page, whose window this is too.
    func takeKeys() {
        guard !isHidden, let window else { return }
        for v in [card, glyph, field] as [NSView] { v.isHidden = false }
        if field.stringValue != overlay.findQuery { field.stringValue = overlay.findQuery }
        lastFocusToken = overlay.findFocusToken
        window.makeFirstResponder(field)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // In its own bar-sized panel the window server's shadow is the bar's. A layer shadow there filled the panel's
        // corners outside the card's rounded ones, and the window's shadow then took that near-square shape: a dark
        // rectangle behind the bar (#1812).
        shade.shows = !(window is FindBarPanel)
        if overlay.findVisible, !isHidden, !inBrowserWindow { window?.makeFirstResponder(field) }
    }

    /// Arc's ↑ or ↓ (FindBarLayout.Arrow), a template the button tints.
    static func arrowImage(up: Bool) -> NSImage {
        let image = NSImage(size: FindBarLayout.Arrow.box, flipped: false) { _ in
            let path = NSBezierPath()
            for s in FindBarLayout.Arrow.strokes(up: up) {
                path.move(to: s.from)
                path.line(to: s.to)
            }
            path.lineWidth = FindBarLayout.Arrow.line
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            NSColor.black.setStroke()
            path.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }

    func controlTextDidChange(_ obj: Notification) {
        overlay.findQuery = field.stringValue
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        performCommand(selector, modifiers: NSApp.currentEvent?.modifierFlags ?? [])
    }

    /// The field editor's commands, with the event's modifiers; the ones the bar doesn't take stay the field's own.
    func performCommand(_ selector: Selector, modifiers: NSEvent.ModifierFlags) -> Bool {
        guard overlay.findVisible else { return false }
        let modifiers = modifiers.intersection([.shift, .control, .option, .command])
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):
            guard let asking = askingController else {
                onFind(overlay.findQuery, !modifiers.contains(.shift))
                return true
            }
            // Return asks as AskOnPagePolicy.returnKey decides (the pill shows when it will); Shift-Return goes back a match.
            if modifiers.isEmpty { asking.submit(shift: false) } else if modifiers == .shift { step(forward: false) } else { return false }
        case #selector(NSResponder.insertLineBreak(_:)) where modifiers == .shift,
             #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)) where modifiers == .shift:
            step(forward: false)
        case #selector(NSResponder.cancelOperation(_:)):
            // Esc folds a grown bar back (AskOnPageBar.escape) before it closes it.
            if let asking = askingController { asking.escape() } else { onClose() }
        // ↑ and ↓ step through the matches as the arrows do; the caret stays where it is (Arc, #1812).
        case #selector(NSResponder.moveUp(_:)), #selector(NSResponder.moveDown(_:)):
            guard let forward = FindBarLayout.step(for: selector == #selector(NSResponder.moveUp(_:)) ? .up : .down) else { return false }
            if askingController != nil || trailing.showsArrows { step(forward: forward) }
            return true
        // In its own window Tab had nowhere else to go.
        case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertBacktab(_:)):
            guard inBrowserWindow, !FindBarKeys.tabLeavesField(buttonTakesKeys: buttons.contains(where: \.canBecomeKeyView)) else { return false }
            field.selectText(nil)
            return true
        default:
            return false
        }
        return true
    }

    /// ↑ ↓, the arrows and Shift-Return: a search the user asked for, which finds even in a conversation, where typing
    /// only asks.
    private func step(forward: Bool) {
        if let asking = askingController { asking.onFind(overlay.findQuery, forward) } else { onFind(overlay.findQuery, forward) }
    }

    override func layout() {
        super.layout()
        card.frame = bounds
        shade.fit(bounds, cornerRadius: OverPageCard.radius)
        if window is FindBarPanel { window?.invalidateShadow() }
        ask?.view.frame = bounds
        // The row is the find bar's 32 pt along the top; an answer opens under it.
        let h = FindBarLayout.size.height, row = NSSize(width: bounds.width, height: h), top = bounds.height - h
        // padding 10, glyph, 6, field (flexible), then "1/27" ↑ ↓ or "NOT FOUND", the pill, then the ✕ in Arc's 26 pt
        // squares (FindBarLayout).
        let squares = FindBarLayout.buttonFrames(in: row, arrows: trailing.showsArrows)
        buttons[2].frame = squares.close.offsetBy(dx: 0, dy: top)
        if let down = squares.down, let up = squares.up {
            buttons[1].frame = down.offsetBy(dx: 0, dy: top)
            buttons[0].frame = up.offsetBy(dx: 0, dy: top)
        }
        var x = (squares.up ?? squares.close).minX
        var textEnd = FindBarLayout.textTrailingEdge(in: row, arrows: trailing.showsArrows)
        if !pill.isHidden {
            let w = pill.fittingWidth
            pill.frame = NSRect(x: textEnd - w, y: top + ((h - AskOnPageBar.pillHeight) / 2).rounded(), width: w, height: AskOnPageBar.pillHeight)
            x = pill.frame.minX - 8
            textEnd = pill.frame.minX - AskOnPageBar.pillGap
        }
        for label in [count, notFound] where !label.isHidden {
            let w = ceil(label.attributedStringValue.size().width), lh = ceil(label.intrinsicContentSize.height)
            label.frame = NSRect(x: textEnd - w - SidebarText.inset, y: top + ((h - lh) / 2).rounded(), width: w + 2 * SidebarText.inset, height: lh)
            x = textEnd - w - 8
        }
        let gw = glyph.image?.size.width ?? 14
        glyph.frame = NSRect(x: 10, y: top, width: gw, height: h)
        let fx = 10 + gw + 6
        let fh = ceil(field.intrinsicContentSize.height)
        field.frame = NSRect(x: fx - SidebarText.inset, y: top + (h - fh) / 2, width: max(0, x - fx + 2 * SidebarText.inset), height: fh)
    }
}

extension FindBarView {
    static var notFoundColor: NSColor {
        NSColor(name: nil) { appearance in
            guard appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua else { return .systemRed }
            let c = FindBarLayout.notFoundRed
            return NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1)
        }
    }

    /// For `openbrowser://debug?findBarParts=`: what the bar shows after its field, its arrows' squares, the empty field's
    /// text, the card's border and shadow, and where the field's caret is.
    var partsReadout: String {
        var shown: String
        switch trailing {
        case .nothing: shown = "nothing"
        case .notFound: shown = notFound.isHidden ? "hidden" : "notFound"
        case .matches(let text): shown = count.isHidden ? "hidden" : "count=\(text)"
        }
        // Ask on Page's pill, where Return asks (AskOnPageBar): in NOT FOUND's place, or after the count.
        if !pill.isHidden { shown = trailing == .nothing ? "ask" : shown + "+ask" }
        let arrows = buttons.dropLast().allSatisfy { !$0.isHidden }
            ? "arrows=" + buttons.dropLast().map { "\(Int($0.frame.midX))" }.joined(separator: ",") : "arrows=none"
        let editor = window?.firstResponder as? NSTextView
        let caret = editor.map { "\($0.selectedRange().location)+\($0.selectedRange().length)" } ?? "-"
        return "\(shown) \(arrows) close=\(Int(buttons[2].frame.midX)) placeholder=\(field.placeholderString ?? "") "
            + "border=\(Int(card.layer?.borderWidth ?? 0)) shadow=\(shade.shows || (window is FindBarPanel && window?.hasShadow == true) ? 1 : 0) caret=\(caret)"
    }

    /// For `openbrowser://debug?findBarLook=`: whose shadow the bar has (the panel's, the window server's, or its layer's), its
    /// window's own pixel just inside the bottom leading corner, outside the card's rounded one ("RRGGBBAA", AA 00 where
    /// nothing is drawn, read by the caller), the ↑ arrow's box in points (#1812), whether a shadow lies under the card,
    /// which darkens it, and whether the card is dark.
    func lookReadout(corner: String) -> String {
        let panelShadow = window is FindBarPanel && window?.hasShadow == true
        let arrow = buttons[0].image.map { String(format: "%.2fx%.2f", $0.size.width, $0.size.height) } ?? "-"
        return "panelShadow=\(panelShadow ? 1 : 0) layerShadow=\(shade.shows ? 1 : 0) corner=\(corner) arrow=\(arrow) under=\(shade.liesUnderCard ? 1 : 0)"
            + " dark=\(card.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? 1 : 0)"
    }

    /// For `openbrowser://debug?findBar=`: the ✕'s square and whether its hover fill shows.
    var closeReadout: String {
        guard let close = buttons.last else { return "close=none" }
        return "close=\(Int(close.frame.width))x\(Int(close.frame.height)) inset=\(Int(bounds.maxX - close.frame.maxX)) hover=\(close.showsHoverFill ? 1 : 0)"
    }

    /// For `openbrowser://debug?findBarHit=`: what a click `dx`, `dy` points (y down) from the ✕'s centre lands on, as AppKit
    /// hit-tests it in the bar; `press` presses the button it hit, as the click would.
    func hit(dx: CGFloat, dy: CGFloat, press: Bool) -> String {
        guard let close = buttons.last else { return "none" }
        let at = NSPoint(x: close.frame.midX + dx, y: close.frame.midY + (isFlipped ? dy : -dy))
        guard let superview, let view = hitTest(convert(at, to: superview)) else { return "none" }
        let names = ["previous", "next", "close"]
        guard let i = buttons.firstIndex(where: { view === $0 || view.isDescendant(of: $0) }) else {
            if view === pill { if press { pill.performClick(nil) }; return "ask" }
            return view === field || view.isDescendant(of: field) ? "field" : "bar"
        }
        if press { buttons[i].performClick(nil) }
        return names[i]
    }

    /// For scenarios: the pointer over a button, as its tracking area would say (synthetic events don't move it).
    func debugHover(_ index: Int?) {
        for (i, b) in buttons.enumerated() { b.debugSetHovered(i == index) }
    }
}

/// The find bar's ▲, ▼ and ✕ as Arc draws its ✕ (FindBarButtons): a 26 pt square around the glyph that takes the
/// click, and while the pointer is in it a faint rounded fill behind the glyph. The cursor stays the arrow, and the
/// fill comes and goes at once, as Arc's.
final class FindBarButton: NSButton {
    private let onPress: () -> Void
    private var hoverArea: NSTrackingArea?
    private var hovered = false {
        didSet { if hovered != oldValue { updateFill() } }
    }
    var showsHoverFill: Bool { layer?.backgroundColor != nil }

    init(symbol: String, label: String, weight: NSFont.Weight = .regular, onPress: @escaping () -> Void) {
        self.onPress = onPress
        super.init(frame: .zero)
        isBordered = false
        imagePosition = .imageOnly
        imageScaling = .scaleNone
        image = SidebarSymbols.image(symbol, size: 13, weight: weight)
        contentTintColor = .labelColor
        setButtonType(.momentaryChange)
        target = self
        action = #selector(fire)
        setAccessibilityLabel(label)
        wantsLayer = true
        layer?.cornerRadius = FindBarButtons.cornerRadius
        layer?.cornerCurve = .continuous
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func fire() { onPress() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
        // The bar moved or came back under a pointer that stood still: no entered or exited event says so.
        if let window {
            hovered = !isHiddenOrHasHiddenAncestor && bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil))
        }
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func viewDidHide() {
        super.viewDidHide()
        hovered = false
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateFill()
    }
    // The bar's panel may not be key: the first click still presses.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func debugSetHovered(_ on: Bool) { hovered = on }

    private func updateFill() {
        let fill = FindBarButtons.hoverFill(dark: effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.backgroundColor = hovered ? NSColor(white: fill.white, alpha: fill.alpha).cgColor : nil
        CATransaction.commit()
    }
}

/// Ask on Page's "Ask ↩" in the find bar (AskOnPageBar): Return's answer while it asks, in the space's colour as the card's
/// Ask button was (#490), white 11 pt semibold on a 22 pt capsule. A click asks, as Return does.
final class AskPillButton: NSButton {
    var onPress: () -> Void = {}
    var fill: NSColor = .controlAccentColor {
        didSet {
            guard fill != oldValue else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer?.backgroundColor = fill.cgColor
            CATransaction.commit()
        }
    }

    init() {
        super.init(frame: .zero)
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = AskOnPageBar.pillHeight / 2
        layer?.cornerCurve = .continuous
        layer?.backgroundColor = fill.cgColor
        attributedTitle = NSAttributedString(string: AskOnPageBar.pillTitle, attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: NSColor.white])
        target = self
        action = #selector(fire)
        setAccessibilityLabel(ControlAccessibility.askButtonName)
        setAccessibilityIdentifier("askOnPageAsk")
    }

    required init?(coder: NSCoder) { fatalError() }

    /// The title and its padding either side.
    var fittingWidth: CGFloat { ceil(attributedTitle.size().width) + 2 * AskOnPageBar.pillPadding }

    @objc private func fire() { onPress() }
    // The bar's panel may not be key: the first click still asks.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The find bar's own window, just the bar's size, over the page windows. The
/// page-sized overlay panel can't take key and would swallow every click on the page.
final class FindBarPanel: NSPanel {
    // MARK: Drawn in the browser window (PeekInWindow.swift, OPENBROWSER_FLAGS=sidebar=window)

    /// The bar in the browser window, or in a Peek's card there, and that window; nil for a window of its own. With them
    /// this panel is never ordered in, and answers for the bar below, as LittleWindow does for a Peek's card.
    private(set) var inWindowHost: PeekInWindowHost?
    private(set) weak var browserWindow: NSWindow?

    /// Into `window`'s content, or a Peek's card when `window` is one drawn in its browser window; nothing for any other.
    func draw(in window: NSWindow) {
        guard inWindowHost == nil, PeekInWindowHost.isOn, let content = super.contentView else { return }
        let card = window as? LittleWindow
        if let card, card.host == nil { return }
        super.contentView = NSView()
        inWindowHost = PeekInWindowHost(content, level: .find, panel: self)
        browserWindow = card?.browserWindow ?? window
    }

    /// On `window`, on top of what is there: a child window, or in its content.
    func attach(to window: NSWindow) {
        guard let host = inWindowHost else {
            if !hangs(on: window) { window.addChildWindow(self, ordered: .above) }
            return
        }
        guard let card = (window as? LittleWindow)?.host else { host.attach(to: window); return }
        if host.superview !== card { card.addSubview(host) }
        host.follow()
    }

    func detach() {
        if inWindowHost == nil { parent?.removeChildWindow(self) }
        orderOut(nil)
    }

    /// The bar slides to `frame` inside an animation group.
    func slide(to frame: NSRect) {
        // Through NSWindow: animator() is AppKit's proxy, not a FindBarPanel, and this final class's own setFrame, called
        // on it directly, read the proxy's memory as the panel's and crashed.
        guard let host = inWindowHost else { let proxy: NSWindow = animator(); proxy.setFrame(frame, display: true); return }
        super.setFrame(frame, display: false)
        if let target = host.target { host.animator().frame = target }
    }

    /// The browser window moved, and the bar with it: only this panel's frame needs to know. Returns by how much.
    func followWindow() -> NSPoint? {
        guard let host = inWindowHost, let shown = host.onScreen else { return nil }
        let by = NSPoint(x: shown.minX - frame.minX, y: shown.minY - frame.minY)
        super.setFrame(shown, display: false)
        return by
    }

    /// For tests: this panel itself is on screen.
    var ownWindowShows: Bool { super.isVisible }

    /// The bar has the keys of its window, whether or not that window has the Mac's.
    var holdsFirstResponder: Bool {
        guard let host = inWindowHost else { return isKeyWindow }
        guard let view = browserWindow?.firstResponder as? NSView else { return false }
        return view.isDescendant(of: host)
    }

    override var contentView: NSView? {
        get { inWindowHost?.content ?? super.contentView }
        set { super.contentView = newValue }
    }
    override var isVisible: Bool { inWindowHost.map { $0.superview != nil && browserWindow?.isVisible == true } ?? super.isVisible }
    override var parent: NSWindow? {
        get { inWindowHost.map { $0.superview == nil ? nil : browserWindow } ?? super.parent }
        set { super.parent = newValue }
    }
    override var isKeyWindow: Bool { inWindowHost == nil ? super.isKeyWindow : browserWindow?.isKeyWindow == true && holdsFirstResponder }
    override var firstResponder: NSResponder? { inWindowHost == nil ? super.firstResponder : holdsFirstResponder ? browserWindow?.firstResponder : nil }
    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        super.setFrame(frameRect, display: flag)
        inWindowHost?.follow()
    }
    override func makeKey() {
        guard let host = inWindowHost else { super.makeKey(); return }
        browserWindow?.makeKey()
        // Ask on Page's card, in the bar's place, takes them itself (AskOnPageTextField).
        host.content.subviews.lazy.compactMap { $0 as? FindBarView }.first?.takeKeys()
    }
    override func orderFront(_ sender: Any?) { if inWindowHost == nil { super.orderFront(sender) } }
    override func makeKeyAndOrderFront(_ sender: Any?) {
        guard inWindowHost != nil else { super.makeKeyAndOrderFront(sender); return }
        browserWindow?.makeKeyAndOrderFront(sender)
        makeKey()
    }
    override func orderOut(_ sender: Any?) {
        guard let host = inWindowHost else { super.orderOut(sender); return }
        host.removeFromSuperview()
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(contentRect: NSRect(origin: .zero, size: OpenBrowserMetrics.findBarSize),
                   styleMask: [.borderless], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        // The bar's shadow (#1812): the window server's, from the card's rounded shape.
        hasShadow = true
        isMovable = false
        hidesOnDeactivate = false
    }

    /// Takes `frame`; a change of width while the bar is up grows it there over AskOnPageBar.growDuration (Ask on Page,
    /// AskOnPageBar), unless Reduce motion is on. A real frame each display frame, so the row lays out at every width:
    /// the window server's own resize animation stretched the bar's last drawing across the new width.
    func place(_ frame: NSRect) {
        // Mid-grow, a new height or position joins it; a new width grows from where the bar is now.
        if let g = growth, g.to.width == frame.width { growth = (g.from, frame, g.start); return }
        guard isVisible, self.frame.width != frame.width, self.frame.width > 0, !ReduceMotion.isOn else {
            growth = nil
            finishGrowth()
            if self.frame != frame { setFrame(frame, display: true) }
            return
        }
        let start = CACurrentMediaTime()
        growth = (self.frame, frame, start)
        if growLink == nil, let view = contentView {
            let link = view.displayLink(target: self, selector: #selector(stepGrowth))
            link.add(to: .main, forMode: .common)
            growLink = link
        }
        // A display link stops when the window leaves the screen; the bar still ends at its size.
        DispatchQueue.main.asyncAfter(deadline: .now() + AskOnPageBar.growDuration + 0.25) { [weak self] in
            if self?.growth?.start == start { self?.finishGrowth() }
        }
    }

    private var growth: (from: NSRect, to: NSRect, start: CFTimeInterval)?
    private var growLink: CADisplayLink?

    @objc private func stepGrowth(_ link: CADisplayLink) {
        guard let g = growth else { return finishGrowth() }
        let t = link.targetTimestamp - g.start
        guard t < AskOnPageBar.growDuration else { return finishGrowth() }
        setFrame(AskOnPageBar.frame(from: g.from, to: g.to, at: t), display: true)
    }

    private func finishGrowth() {
        growLink?.invalidate()
        growLink = nil
        guard let g = growth else { return }
        growth = nil
        setFrame(g.to, display: true)
    }
}
