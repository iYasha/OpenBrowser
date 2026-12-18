import AppKit

/// OpenBrowser's one permission prompt, wherever it shows: hanging from the address field's site controls in AppKit's
/// popover (#943), or on `PermissionCardView` over a page that has none (a Little Window, a hidden sidebar). Arc 1.174's
/// popover, measured at 1x from giladgd's screenshot of Meet asking for the camera and microphone: 236 pt wide; a
/// 30 pt round badge with the request's symbol 13 pt in; the question in 13 pt from 53 pt in, its first line level
/// with the badge's top; Not Now and Allow, 104 × 32 pt each, 8 pt apart, 12 pt under the question and 12 pt above
/// the bottom. Arc's popover has no line under its buttons: the choice stays editable in the site controls.
///
/// The site is its host in bold, so who is asking reads first. Allow is the dialogs' accent (`DialogPalette`'s #3239FB)
/// and Not Now the ink at 7 %, in both appearances. Return answers Allow and Esc Not Now once the prompt has the keys
/// (a click on it): it never takes them from the page, so a page can't time a request under a Return being typed.
final class PermissionPromptView: NSView {
    static let width: CGFloat = 236
    static let inset: CGFloat = 13
    static let badgeSize: CGFloat = 30
    static let textLeading: CGFloat = 53
    static let buttonSize = NSSize(width: 104, height: 32)
    static let buttonGap: CGFloat = 8
    static let gap: CGFloat = 12

    /// "Allow <host> to …?" (`PermissionPrompt.question`), and the SF Symbol in the badge.
    let question: String
    let symbol: String
    private let actions: DialogActions
    private let press: (Int) -> Void
    private let badge = NSView()
    private let glyph = NSImageView()
    private let label = NSTextField(wrappingLabelWithString: "")
    private(set) var buttons: [PromptButton] = []

    /// `actions` hold Allow and Not Now (the `.cancel` one); `press` gets the index into `actions`.
    init(origin: String, kinds: UInt, actions: [DialogAction], press: @escaping (Int) -> Void) {
        question = PermissionPrompt.question(origin: origin, kinds: kinds)
        symbol = PermissionPrompt.symbol(kinds: kinds)
        self.actions = DialogActions(actions)
        self.press = press
        super.init(frame: .zero)
        badge.wantsLayer = true
        badge.layer?.cornerRadius = Self.badgeSize / 2
        addSubview(badge)
        glyph.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .semibold))
        glyph.contentTintColor = .secondaryLabelColor
        glyph.imageAlignment = .alignCenter
        badge.addSubview(glyph)
        let text = NSMutableAttributedString(string: question, attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.labelColor])
        if let site = PermissionPrompt.siteRange(in: question, origin: origin) {
            text.addAttribute(.font, value: NSFont.boldSystemFont(ofSize: 13), range: NSRange(site, in: question))
        }
        label.attributedStringValue = text
        label.maximumNumberOfLines = 0
        label.preferredMaxLayoutWidth = Self.width - Self.textLeading - Self.inset
        label.setAccessibilityLabel(question)
        addSubview(label)
        for (i, action) in actions.enumerated() {
            let button = PromptButton(title: action.title, prominent: action.role != .cancel)
            button.action = { press(i) }
            buttons.append(button)
            addSubview(button)
        }
        // Not Now on the left, Allow on the right.
        buttons.sort { a, _ in !a.prominent }
        setFrameSize(fittingSize)
        refreshColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    private var textHeight: CGFloat { ceil(label.fittingSize.height) }

    override var fittingSize: NSSize {
        NSSize(width: Self.width, height: Self.inset + max(textHeight, Self.badgeSize) + Self.gap + Self.buttonSize.height + Self.gap)
    }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        badge.frame = NSRect(x: Self.inset, y: Self.inset, width: Self.badgeSize, height: Self.badgeSize)
        glyph.frame = badge.bounds
        let width = Self.width - Self.textLeading - Self.inset
        label.frame = NSRect(x: Self.textLeading, y: Self.inset - 1, width: width, height: textHeight)
        let top = Self.inset + max(textHeight, Self.badgeSize) + Self.gap
        for (i, b) in buttons.enumerated() {
            b.frame = NSRect(x: Self.inset + CGFloat(i) * (Self.buttonSize.width + Self.buttonGap), y: top,
                             width: Self.buttonSize.width, height: Self.buttonSize.height)
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshColors()
    }

    private func refreshColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            badge.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
        }
        buttons.forEach { $0.needsDisplay = true }
    }

    // MARK: Keys, once the prompt has them

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// A click on the prompt (not on a button) gives it the keys, in the popover and on the card alike.
    override func mouseDown(with event: NSEvent) {
        window?.makeKey()
        window?.makeFirstResponder(self)
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76: if let i = actions.defaultIndex { press(i) } else { super.keyDown(with: event) }
        case 53: cancelOperation(nil)
        default: super.keyDown(with: event)
        }
    }

    override func cancelOperation(_ sender: Any?) {
        if let i = actions.cancelIndex { press(i) }
    }

    /// The prompt's two buttons: Allow in the dialogs' accent with a white title, Not Now the ink at 7 %, both
    /// darker while pressed.
    final class PromptButton: NSView {
        var action: () -> Void = {}
        let title: String
        let prominent: Bool
        private let label = NSTextField(labelWithString: "")
        private var pressed = false { didSet { needsDisplay = true } }

        init(title: String, prominent: Bool) {
            self.title = title
            self.prominent = prominent
            super.init(frame: .zero)
            label.stringValue = title
            label.font = .systemFont(ofSize: 13, weight: .semibold)
            label.textColor = prominent ? .white : .labelColor
            label.alignment = .center
            addSubview(label)
            setAccessibilityElement(true)
            setAccessibilityRole(.button)
            setAccessibilityLabel(title)
        }

        required init?(coder: NSCoder) { fatalError() }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func layout() {
            super.layout()
            let h = ceil(label.fittingSize.height)
            label.frame = NSRect(x: 0, y: (bounds.height - h) / 2, width: bounds.width, height: h)
        }

        override func draw(_ dirtyRect: NSRect) {
            let path = NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8)
            if prominent {
                let accent = NSColor(DialogPalette.light.accentFill)
                (pressed ? accent.blended(withFraction: 0.15, of: .black) ?? accent : accent).setFill()
            } else {
                NSColor.labelColor.withAlphaComponent(pressed ? 0.15 : 0.07).setFill()
            }
            path.fill()
        }

        override func mouseDown(with event: NSEvent) { pressed = true }

        override func mouseUp(with event: NSEvent) {
            pressed = false
            if bounds.contains(convert(event.locationInWindow, from: nil)) { action() }
        }

        override func accessibilityPerformPress() -> Bool { action(); return true }
    }
}

/// The prompt where no site controls show it a popover (a Little Window, a hidden sidebar): the same
/// `PermissionPromptView` on the popover's own glass, with its 12 pt corners, hairline edge and shadow, so it follows
/// Light and Dark as the popover does. `PermissionPopover` puts it in a panel over the page's top left corner, 12 pt in.
/// It replaces Arc 1.172.2's navy card (#371), which named the full origin and pointed at a lock not on screen.
final class PermissionCardView: NSView {
    static let radius: CGFloat = 12
    let prompt: PermissionPromptView
    private let glass = NSVisualEffectView()

    init(origin: String, kinds: UInt, actions: [DialogAction], press: @escaping (Int) -> Void) {
        prompt = PermissionPromptView(origin: origin, kinds: kinds, actions: actions, press: press)
        super.init(frame: NSRect(origin: .zero, size: prompt.fittingSize))
        wantsLayer = true
        layer?.cornerRadius = Self.radius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = false
        layer?.borderWidth = 1
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.2
        layer?.shadowRadius = 10
        layer?.shadowOffset = CGSize(width: 0, height: -4)
        glass.material = .popover
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.maskImage = Self.mask
        addSubview(glass)
        addSubview(prompt)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(prompt.question)
        refreshEdge()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var fittingSize: NSSize { prompt.fittingSize }

    override func layout() {
        super.layout()
        glass.frame = bounds
        prompt.frame = bounds
        layer?.shadowPath = CGPath(roundedRect: bounds, cornerWidth: Self.radius, cornerHeight: Self.radius, transform: nil)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshEdge()
    }

    /// The popover's hairline: the ink at 10 % over the glass.
    private func refreshEdge() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.1).cgColor
        }
    }

    /// The card takes clicks without making OpenBrowser's window lose key, as the popover does.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private static let mask: NSImage = {
        let edge = 2 * radius + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }()
}
