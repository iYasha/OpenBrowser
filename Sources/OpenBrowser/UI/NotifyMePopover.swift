import AppKit

/// What the Notify Me popover needs to know about the page, and what its buttons do. `confirm` returns why the watch
/// couldn't be made (the popover stays open and says so), or nil when it was.
struct NotifyMeModel {
    var host: String
    var pageTitle: String
    /// The page's watch while it has one: the popover then edits it, and can stop it.
    var watch: PageWatch?
    /// System Settings has OpenBrowser's notifications off: matches show in OpenBrowser alone, and the popover says so.
    var notificationsOff: Bool
    var confirm: (_ lookFor: String, _ interval: PageWatchInterval) -> PageWatchAddRefusal? = { _, _ in nil }
    var stopWatching: () -> Void = {}
}

/// Notify Me's popover (OpenBrowser's own, Arc had none), one of the toolbar popovers (PopoverSpec, UI audit C3): it
/// asks one question. A bell badge beside "Tell me when this page changes", a field for what to look for ("Any change"
/// while empty), then the frequency as a menu button beside Notify Me (Done on a page already watched), and Stop
/// Watching under them on a watched page. It hangs under the site controls' button, like the Site Control Center.
@MainActor
final class NotifyMePopover: NSObject, NSPopoverDelegate {
    private var popover: NSPopover?
    var isShown: Bool { popover?.isShown == true }
    /// The shown popover's controls, for scenarios.
    private(set) weak var content: NotifyMePopoverView?

    func show(relativeTo rect: NSRect, of view: NSView, model: NotifyMeModel) {
        if let p = popover, p.isShown { p.performClose(nil) }
        let p = NSPopover()
        p.behavior = .transient
        p.animates = true
        p.delegate = self
        p.appearance = NSAppearance(named: SystemAppearance.shared.isDark ? .darkAqua : .aqua)
        var m = model
        let confirm = model.confirm
        m.confirm = { [weak p] lookFor, interval in
            let refusal = confirm(lookFor, interval)
            if refusal == nil { p?.performClose(nil) }
            return refusal
        }
        let stop = model.stopWatching
        m.stopWatching = { [weak p] in p?.performClose(nil); stop() }
        let v = NotifyMePopoverView(model: m)
        v.onClose = { [weak p] in p?.performClose(nil) }
        v.onResize = { [weak p] size in p?.contentSize = size }
        let host = NSViewController()
        host.view = v
        host.preferredContentSize = v.frame.size
        p.contentViewController = host
        popover = p
        content = v
        p.show(relativeTo: rect, of: view, preferredEdge: .minY)
    }

    func close() { popover?.performClose(nil) }

    func popoverDidClose(_ notification: Notification) {
        popover = nil
        content = nil
    }
}

final class NotifyMePopoverView: NSView, NSTextFieldDelegate {
    static let width = PopoverSpec.width

    private let model: NotifyMeModel
    private let badge = NSView()
    private let bell = NSImageView()
    private let question = NSTextField(wrappingLabelWithString: NotifyMePopoverCopy.question)
    private let fieldBox = NSView()
    let field = NSTextField(string: "")
    let frequency: TranslatePopoverButton
    private let error = NSTextField(wrappingLabelWithString: "")
    private let notificationsNote = NSTextField(wrappingLabelWithString: L10n.tr("Notifications for OpenBrowser are turned off in System Settings, so matches will show in OpenBrowser only."))
    let primary: TranslatePopoverButton
    let stop: TranslatePopoverButton?
    private(set) var interval: PageWatchInterval

    var onClose: () -> Void = {}
    var onResize: (NSSize) -> Void = { _ in }

    /// What the popover says under its field, for scenarios.
    var errorText: String { error.stringValue }
    var notificationsNoteIsShown: Bool { !notificationsNote.isHidden }

    init(model: NotifyMeModel) {
        self.model = model
        interval = model.watch?.interval ?? .daily
        frequency = TranslatePopoverButton(title: NotifyMePopoverCopy.frequency(interval), prominent: false, menu: true)
        primary = TranslatePopoverButton(title: NotifyMePopoverCopy.confirm(watching: model.watch != nil), prominent: true)
        stop = model.watch == nil ? nil : TranslatePopoverButton(title: L10n.tr("Stop Watching"), prominent: false)
        super.init(frame: NSRect(origin: .zero, size: NSSize(width: Self.width, height: 160)))
        badge.wantsLayer = true
        badge.layer?.cornerRadius = PopoverSpec.badge / 2
        bell.image = NSImage(systemSymbolName: "bell", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        badge.addSubview(bell)
        fieldBox.wantsLayer = true
        fieldBox.layer?.cornerRadius = PopoverSpec.fieldRadius
        fieldBox.layer?.cornerCurve = .continuous
        fieldBox.layer?.borderWidth = 1

        question.font = .systemFont(ofSize: PopoverSpec.textSize)
        question.maximumNumberOfLines = 2
        // The page it watches, for VoiceOver: the popover hangs under that page's own button.
        question.setAccessibilityHelp(model.pageTitle.isEmpty ? model.host : model.pageTitle)
        for label in [error, notificationsNote] {
            label.font = .systemFont(ofSize: 12)
            label.maximumNumberOfLines = 0
        }
        error.isHidden = true
        notificationsNote.isHidden = !model.notificationsOff

        field.font = .systemFont(ofSize: PopoverSpec.textSize)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.stringValue = model.watch?.lookFor ?? ""
        field.delegate = self
        field.setAccessibilityLabel(L10n.tr("What should OpenBrowser look for?"))
        field.setAccessibilityIdentifier("notifyMeLookFor")
        fieldBox.addSubview(field)

        for v in [badge, question, fieldBox, error, notificationsNote, frequency, primary] as [NSView] { addSubview(v) }
        if let stop { addSubview(stop) }

        frequency.setAccessibilityLabel(L10n.tr("Frequency"))
        frequency.setAccessibilityValue(interval.title)
        frequency.setAccessibilityIdentifier("notifyMeFrequency")
        frequency.action = { [weak self] in self?.showFrequencies() }
        primary.setAccessibilityIdentifier("notifyMeConfirm")
        primary.action = { [weak self] in self?.confirm() }
        stop?.setAccessibilityIdentifier("notifyMeStop")
        stop?.action = { [weak self] in self?.model.stopWatching() }
        question.setAccessibilityIdentifier("notifyMeTitle")
        error.setAccessibilityIdentifier("notifyMeError")
        error.setAccessibilityRole(.staticText)
        notificationsNote.setAccessibilityIdentifier("notifyMeNotificationsOff")
        reflow()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    // MARK: Looks

    /// The popover's own appearance (it follows macOS), as TranslatePopoverView's: no fill of its own over the material.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        let ink = TranslatePopoverButton.ink(for: self)
        // Without this the fills fade for a quarter of a second when the appearance flips.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        badge.layer?.backgroundColor = ink.withAlphaComponent(0.08).cgColor
        fieldBox.layer?.backgroundColor = (ink == .white ? NSColor.black.withAlphaComponent(0.2) : NSColor.white).cgColor
        fieldBox.layer?.borderColor = ink.withAlphaComponent(0.12).cgColor
        CATransaction.commit()
        bell.contentTintColor = ink.withAlphaComponent(0.82)
        question.textColor = .labelColor
        field.textColor = .labelColor
        field.placeholderAttributedString = NSAttributedString(string: NotifyMePopoverCopy.placeholder, attributes: [
            .font: field.font ?? NSFont.systemFont(ofSize: PopoverSpec.textSize), .foregroundColor: ink.withAlphaComponent(0.4)])
        notificationsNote.textColor = ink.withAlphaComponent(0.55)
        error.textColor = .systemRed
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        viewDidChangeEffectiveAppearance()
        guard let window else { return }
        // The field takes the keys at once: the popover is for typing one sentence.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window === window else { return }
            window.makeFirstResponder(self.field)
        }
    }

    // MARK: Layout

    private struct Rows {
        var badge: CGRect, question: CGRect, field: CGFloat
        var error: CGFloat, errorHeight: CGFloat, note: CGFloat, noteHeight: CGFloat, buttons: CGFloat, stop: CGFloat, height: CGFloat
    }

    private func rows() -> Rows {
        let inset = PopoverSpec.inset, gap = PopoverSpec.rowGap
        func height(_ label: NSTextField, width: CGFloat = PopoverSpec.contentWidth) -> CGFloat {
            label.isHidden ? 0 : ceil(label.sizeThatFits(NSSize(width: width, height: 10_000)).height)
        }
        let row = PopoverSpec.badgeRow(top: inset, textHeight: height(question, width: PopoverSpec.textWidthBesideBadge))
        var y = inset + row.height + gap
        let fieldY = y
        y += PopoverSpec.fieldHeight
        var errorY: CGFloat = 0, noteY: CGFloat = 0
        let errorHeight = height(error), noteHeight = height(notificationsNote)
        if errorHeight > 0 { y += 8; errorY = y; y += errorHeight }
        if noteHeight > 0 { y += 8; noteY = y; y += noteHeight }
        y += gap
        let buttonsY = y
        y += PopoverSpec.buttonHeight
        var stopY: CGFloat = 0
        if stop != nil { y += PopoverSpec.buttonGap; stopY = y; y += PopoverSpec.buttonHeight }
        y += inset
        return Rows(badge: row.badge, question: row.text, field: fieldY, error: errorY, errorHeight: errorHeight, note: noteY,
                    noteHeight: noteHeight, buttons: buttonsY, stop: stopY, height: y)
    }

    /// Sizes the popover to its lines: the error and the notifications note come and go.
    private func reflow() {
        let h = rows().height
        guard frame.height != h else { needsLayout = true; return }
        setFrameSize(NSSize(width: Self.width, height: h))
        onResize(frame.size)
    }

    override func layout() {
        super.layout()
        let inset = PopoverSpec.inset
        let w = PopoverSpec.contentWidth
        let r = rows()
        badge.frame = r.badge
        bell.frame = badge.bounds
        question.frame = r.question
        fieldBox.frame = NSRect(x: inset, y: r.field, width: w, height: PopoverSpec.fieldHeight)
        let fh = ceil(field.intrinsicContentSize.height)
        field.frame = NSRect(x: 8, y: (PopoverSpec.fieldHeight - fh) / 2, width: w - 16, height: fh)
        error.frame = NSRect(x: inset, y: r.error, width: w, height: r.errorHeight)
        notificationsNote.frame = NSRect(x: inset, y: r.note, width: w, height: r.noteHeight)
        let pair = PopoverSpec.pair(top: r.buttons)
        frequency.frame = pair.leading
        primary.frame = pair.trailing
        stop?.frame = NSRect(x: inset, y: r.stop, width: w, height: PopoverSpec.buttonHeight)
    }

    /// For openbrowser://debug?popoverSpec=: the popover against PopoverSpec.
    var specReadout: String {
        "\(popoverFrameReadout) badge=\(Int(badge.frame.width)) text=\(Int(question.font?.pointSize ?? 0)) "
            + "buttons=" + ([frequency, primary] + (stop.map { [$0] } ?? [])).map(\.specReadout).joined(separator: ",")
    }

    // MARK: Actions

    /// The frequency menu, under its button.
    func frequencyMenu() -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        for choice in PageWatchInterval.allCases {
            let item = BlockMenuItem(title: choice.title) { [weak self] in self?.choose(choice) }
            item.state = choice == interval ? .on : .off
            m.addItem(item)
        }
        return m
    }

    private func showFrequencies() {
        frequencyMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: frequency.bounds.height + 4), in: frequency)
    }

    func choose(_ choice: PageWatchInterval) {
        interval = choice
        frequency.setTitle(NotifyMePopoverCopy.frequency(choice))
        frequency.setAccessibilityValue(choice.title)
    }

    func confirm() {
        show(error: model.confirm(field.stringValue, interval)?.message)
    }

    /// For scenarios: what is typed in the field, as if typed.
    func type(_ text: String) {
        field.stringValue = String(text.prefix(PageWatch.maximumLookForLength))
        show(error: nil)
    }

    private func show(error message: String?) {
        error.stringValue = message ?? ""
        error.isHidden = message == nil
        reflow()
    }

    // MARK: Field

    func controlTextDidChange(_ obj: Notification) {
        if field.stringValue.count > PageWatch.maximumLookForLength {
            field.stringValue = String(field.stringValue.prefix(PageWatch.maximumLookForLength))
        }
        if !error.isHidden { show(error: nil) }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): confirm(); return true
        case #selector(NSResponder.cancelOperation(_:)): onClose(); return true
        default: return false
        }
    }

    override func cancelOperation(_ sender: Any?) { onClose() }
}
