import AppKit
import OpenBrowserCEF
import SwiftUI

/// `NSColor` for a white or black wash over the strip.
private extension NSColor {
    convenience init(_ wash: LittleChromeTones.Wash) { self.init(white: wash.white, alpha: wash.alpha) }
}

/// The strip's controls, drawn by AppKit: the browser window's ← → ↻, its address ("domain / Title" with the copy-link
/// glyph) centred in a pill with the profile indicator and the extensions icon at its ends, and the "Open in <Space> ⌘O | ⌄"
/// button. A deviation from Arc (Ivan, 24 Dec 2026): Little Arc has Back alone, and the host with a magnifier.
/// Clicks land here and go on to the control under them. They work on the first click even when the page window holds key
/// status, and only the empty parts of the strip drag the window (a press on the pill or a button must not start a
/// window-move session).
@MainActor
final class LittleToolbarView: NSView {
    private let state: LittleWindowState
    private let actions: LittleWindowActions
    private let store: SidebarStore
    private let gradient = CAGradientLayer()
    private let nav: [LittleNavButtons.Button: ToolbarGlyphButton] = [.back: .init(), .forward: .init(), .refresh: .init()]
    private let pill = NSView()
    private let address = ToolbarURLButton()
    /// The site as the address reads it, without the title.
    private var host = ""
    private let puzzle = LittleIconView(symbol: "puzzlepiece.extension", size: 15, weight: ToolbarComposition.littleWindowGlyphWeight)
    private let profileChip = LittleProfileChip()
    private let openButton = NSView()
    private let openPart = AccessibleControlView()
    private let openLabel = NSTextField.sidebarLabel(size: 13, weight: .medium)
    /// "Open in <Space>", and "Open" on a narrow strip (LittleStripRoom).
    private var openTitle = NSAttributedString(), shortOpenTitle = NSAttributedString()
    private let badge = NSView()
    private let badgeLabel = NSTextField.sidebarLabel(size: 11, weight: .medium)
    private let divider = NSView()
    private let chevronPart = AccessibleControlView()
    private let chevron = NSImageView()
    /// The colours the strip is drawn in, from the Mac's appearance as the window opened.
    private var tones: LittleChromeTones?
    /// Told the strip's colours, for the window behind the page's rim and its traffic lights; at once when set.
    var onStrip: ((LittleChromeTones) -> Void)? { didSet { if let tones { onStrip?(tones) } } }

    init(state: LittleWindowState, actions: LittleWindowActions, store: SidebarStore) {
        self.state = state
        self.actions = actions
        self.store = store
        super.init(frame: .zero)
        wantsLayer = true
        gradient.startPoint = CGPoint(x: 0, y: 0.5)
        gradient.endPoint = CGPoint(x: 1, y: 0.5)
        layer?.insertSublayer(gradient, at: 0)
        for b in LittleNavButtons.Button.allCases { addSubview(nav[b]!) }
        nav[.back]!.action = { [weak self] in self?.actions.goBack() }
        nav[.forward]!.action = { [weak self] in self?.actions.goForward() }
        nav[.refresh]!.action = { [weak self] in self?.actions.reload() }
        pill.wantsLayer = true
        pill.layer?.cornerRadius = Self.pillRadius
        pill.layer?.cornerCurve = .continuous
        addSubview(pill)
        address.selectedInk = .selectedTextColor
        address.action = { [weak self] in self?.actions.editAddress() }
        address.onCopy = { [weak self] in self?.actions.copyURL() }
        address.onCommit = { [weak self] in self?.actions.commitAddress($0) }
        address.onEditingChange = { [weak self] editing in
            self?.needsLayout = true
            if !editing { self?.actions.addressEditEnded() }
        }
        pill.addSubview(profileChip)
        pill.addSubview(address)
        pill.addSubview(puzzle)
        openButton.wantsLayer = true
        openButton.layer?.cornerRadius = 7
        openButton.layer?.cornerCurve = .continuous
        openButton.layer?.masksToBounds = true
        openButton.layer?.borderWidth = 1
        addSubview(openButton)
        openPart.wantsLayer = true
        openButton.addSubview(openPart)
        openPart.addSubview(openLabel)
        badge.wantsLayer = true
        badge.layer?.cornerRadius = 4
        badge.layer?.cornerCurve = .continuous
        badgeLabel.stringValue = "⌘O"
        badge.addSubview(badgeLabel)
        openPart.addSubview(badge)
        divider.wantsLayer = true
        openButton.addSubview(divider)
        chevronPart.wantsLayer = true
        chevron.imageScaling = .scaleNone
        chevronPart.addSubview(chevron)
        openButton.addSubview(chevronPart)
        // The puzzle piece and "Open in" were drawn views the strip's mouseUp routes clicks to: VoiceOver read the
        // glyphs as images and the button as text, and pressed none of them (F4).
        puzzle.axName = ControlAccessibility.littleExtensionsName
        puzzle.axPress = { [weak self] in self?.actions.toggleExtensions(); return self != nil }
        openPart.axPress = { [weak self] in
            guard let self, !self.state.url.isEmpty else { return false }
            self.actions.promote(nil)
            return true
        }
        profileChip.axPress = { [weak self] in
            guard let self else { return false }
            self.actions.showProfileMenu(self.profileChip)
            return true
        }
        chevronPart.axName = ControlAccessibility.littleMoveName
        chevronPart.axPress = { [weak self] in self?.actions.togglePopup(); return self != nil }
        AccessibleControlView.hideFromAccessibility(chevron)
        sync()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    // MARK: What it shows

    private struct Shown {
        var url: String, title: String, waiting: Bool
        var canGoBack: Bool, canGoForward: Bool, isLoading: Bool
        var hover: LittleHover, popupOpen: Bool
        var space: Space, showsChevron: Bool
        /// The page's profile, nil while Default is the only one (Arc's shouldShowProfileIndicators).
        var profile: String?
        var showsPuzzle: Bool, extensionsOpen: Bool
        var tones: LittleChromeTones, settings: AppSettings
    }

    private let observation = ObservationGate()
    private var refreshTracker = RefreshButton.Tracker()
    private var refreshRecheck: DispatchWorkItem?

    private func sync() {
        apply(observation.track({ read() }) { [weak self] in self?.sync() })
    }

    private func read() -> Shown {
        Shown(url: state.url, title: state.titleIsCurrent ? state.title : "", waiting: state.awaitsFirstResponse,
              canGoBack: state.canGoBack, canGoForward: state.canGoForward, isLoading: state.isLoading,
              hover: state.hover, popupOpen: state.popupOpen, space: store.space(state.targetSpaceID) ?? store.focusedSpace,
              showsChevron: LittleMoveMenu.showsChevron(spaces: store.spaceOrder.count),
              profile: store.profiles.isEmpty ? nil : store.profileName(state.profileID),
              showsPuzzle: LittleExtensionsMenu.showsButton(extensions: state.extensionCount), extensionsOpen: state.extensionsOpen,
              tones: state.chromeTones(store: store), settings: store.settings)
    }

    private func apply(_ m: Shown) {
        let tones = m.tones
        if tones != self.tones { paint(tones) }
        showNavigation(m)
        showAddress(m)
        if state.showsChevron != m.showsChevron { state.showsChevron = m.showsChevron }
        divider.isHidden = !m.showsChevron
        chevronPart.isHidden = !m.showsChevron
        pill.layer?.backgroundColor = NSColor(m.hover == .pill ? tones.pillHover : tones.pill).cgColor
        puzzle.hovered = m.hover == .puzzle || m.extensionsOpen
        puzzle.isHidden = !m.showsPuzzle
        profileChip.name = m.profile ?? ""
        profileChip.hovered = m.hover == .profile
        let font = NSFont.systemFont(ofSize: 13, weight: .medium)
        let text = NSMutableAttributedString(string: L10n.tr("Open in "), attributes: [.font: font, .foregroundColor: NSColor(tones.label)])
        text.append(NSAttributedString(string: SpaceMenuTitle.named(m.space.title, prefix: L10n.tr("Open in ")).displayedName,
                                       attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .bold), .foregroundColor: NSColor(tones.spaceName)]))
        openTitle = text
        shortOpenTitle = NSAttributedString(string: L10n.tr("Open"), attributes: [.font: font, .foregroundColor: NSColor(tones.label)])
        openButton.arcHelp = "Open as Tab (⌘O)"
        openButton.setAccessibilityHelp("Open this page in \(m.space.title) as a tab")
        openPart.axName = ControlAccessibility.littleOpenName(space: m.space.title)
        openPart.layer?.backgroundColor = m.hover == .open ? NSColor(tones.buttonHover).cgColor : nil
        chevronPart.layer?.backgroundColor = m.hover == .chevron ? NSColor(tones.buttonHover).cgColor : nil
        chevron.image = SidebarSymbols.image(m.popupOpen ? "chevron.up" : "chevron.down", size: 10, weight: .bold)
        needsLayout = true
    }

    /// ← → ↻ as the browser window's toolbar draws them, in the strip's inks; ↻ turns into ✕ half a second into a load.
    private func showNavigation(_ m: Shown) {
        func show(_ button: LittleNavButtons.Button, _ symbol: String, help: String, enabled: Bool = true, size: CGFloat = 14, animated: Bool = false) {
            nav[button]!.configure(symbol: symbol, image: nil, help: help, enabled: enabled, width: LittleNavButtons.size, iconSize: size,
                                   weight: ToolbarComposition.navigationGlyphWeight.nsWeight, tint: NSColor(m.tones.icon),
                                   hover: NSColor(m.tones.iconHover), animated: animated, disabledOpacity: 0.45)
        }
        show(.back, "arrow.left", help: L10n.tr("Go Back (⌘[)"), enabled: m.canGoBack)
        show(.forward, "arrow.right", help: L10n.tr("Go Forward (⌘])"), enabled: m.canGoForward)
        let refresh = refreshTracker.update(key: "", isLoading: m.isLoading, ignoresCache: false, developerMode: false, now: Date())
        show(.refresh, SidebarSymbols.refresh(refresh.glyph), help: L10n.tr("Refresh (⌘R)"),
             size: refresh.glyph == .stop ? 14 : CGFloat(ToolbarComposition.reloadGlyphPointSize), animated: true)
        refreshRecheck?.cancel()
        refreshRecheck = refresh.recheck.map { delay in
            let work = DispatchWorkItem { [weak self] in self?.sync() }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
            return work
        }
    }

    /// The host and the page's title. A page without a host (an internal page, a file) keeps its address. An http page has
    /// the red crossed-out lock before its host (NotSecureMark, #330). It and the title wait for the page's first response.
    private func showAddress(_ m: Shown) {
        let insecure = !m.waiting && LittleAddress.isInsecure(m.url)
        host = m.url.isEmpty ? "" : LittleAddress.host(of: m.url) ?? SuggestionEngine.humanURL(m.url)
        address.isHidden = m.url.isEmpty
        address.show(host: host, path: "",
                     titleSuffix: m.waiting ? "" : AddressPageTitle.suffix(m.title, url: m.url, host: host, settings: m.settings),
                     url: m.url, developer: false, fg: NSColor(m.tones.text), fgDim: NSColor(m.tones.icon), hover: .clear,
                     copyHover: NSColor(m.tones.iconHover), notSecure: insecure ? NSColor(m.tones.padlock) : nil)
        profileChip.isHidden = LittleAddressAccessory.pick(showsProfile: m.profile != nil, insecure: insecure) != .profileIndicator
    }

    /// Draws the strip and its controls in `tones`.
    private func paint(_ tones: LittleChromeTones) {
        self.tones = tones
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.colors = [NSColor(tones.left).cgColor, NSColor(tones.right).cgColor]
        openButton.layer?.backgroundColor = NSColor(tones.button).cgColor
        openButton.layer?.borderColor = NSColor(tones.buttonBorder).cgColor
        badge.layer?.backgroundColor = NSColor(tones.badge).cgColor
        divider.layer?.backgroundColor = NSColor(tones.buttonBorder).cgColor
        CATransaction.commit()
        badgeLabel.textColor = NSColor(tones.badgeText)
        chevron.contentTintColor = NSColor(tones.label)
        puzzle.tones = tones
        profileChip.tones = tones
        // The selection's colours are the strip's, not the Mac's: the strip keeps the appearance it opened in (#1178).
        address.appearance = NSAppearance(named: tones.light ? .aqua : .darkAqua)
        onStrip?(tones)
    }

    // MARK: Layout

    private static let pillRadius: CGFloat = 8
    /// The puzzle piece's hover square, 2 pt in from the pill's right end.
    private static let puzzleBox: CGFloat = 26

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = bounds
        CATransaction.commit()
        let w = bounds.width, ch = LittleMetrics.controlHeight, y: CGFloat = 8
        // Open button: 10 + "Open in <space>" + 6 + ⌘O (5 + text + 5) + 8 | 1 | 29 (no ⌄ with one space); narrow, 10 + "Open" + 10.
        let badgeW = ceil(badgeLabel.attributedStringValue.size().width) + 10
        let titleW = ceil(openTitle.size().width), shortW = ceil(shortOpenTitle.size().width)
        let fullPart = 10 + titleW + 6 + badgeW + 8, shortPart = 10 + shortW + 10
        let chevronW = chevronPart.isHidden ? 0 : 1 + LittleMetrics.chevronWidth
        func openLeft(_ part: CGFloat) -> CGFloat { w - LittleMetrics.rightMargin - part - chevronW }
        let chipW = profileChip.isHidden ? 0 : profileChip.fittingWidth
        let leading = chipW > 0 ? LittleMetrics.profileChipLeading + chipW : 0
        let trailing = puzzle.isHidden ? 0 : 2 + Self.puzzleBox
        let plan = LittleStripRoom.plan(pillRight: openLeft(fullPart) - LittleMetrics.pillGap,
                                        shortPillRight: openLeft(shortPart) - LittleMetrics.pillGap, taken: leading + trailing)
        let partW = plan.shortOpen ? shortPart : fullPart, tw = plan.shortOpen ? shortW : titleW
        openButton.frame = NSRect(x: openLeft(partW), y: y, width: partW + chevronW, height: ch)
        openPart.frame = NSRect(x: 0, y: 0, width: partW, height: ch)
        openLabel.attributedStringValue = plan.shortOpen ? shortOpenTitle : openTitle
        openLabel.frame = NSRect(x: 10 - SidebarText.inset, y: (ch - 16) / 2, width: tw + 2 * SidebarText.inset, height: 16)
        badge.isHidden = plan.shortOpen
        badge.frame = NSRect(x: 10 + tw + 6, y: (ch - 16) / 2, width: badgeW, height: 16)
        badgeLabel.frame = NSRect(x: 5 - SidebarText.inset, y: (16 - 14) / 2, width: badgeW - 10 + 2 * SidebarText.inset, height: 14)
        divider.frame = NSRect(x: partW, y: 0, width: 1, height: ch)
        chevronPart.frame = NSRect(x: partW + 1, y: 0, width: LittleMetrics.chevronWidth, height: ch)
        chevron.frame = chevronPart.bounds
        nav[.refresh]!.isHidden = !plan.refresh
        for (button, view) in nav {
            view.iconRowHeight = LittleNavButtons.size
            view.frame = NSRect(x: LittleNavButtons.left(of: button), y: y, width: LittleNavButtons.size, height: LittleNavButtons.size)
        }
        let pillLeft = LittleNavButtons.pillLeft(refresh: plan.refresh)
        let pillW = max(0, openButton.frame.minX - LittleMetrics.pillGap - pillLeft)
        pill.frame = NSRect(x: pillLeft, y: y, width: pillW, height: ch)
        profileChip.frame = NSRect(x: LittleMetrics.profileChipLeading, y: (ch - LittleProfileChip.height) / 2,
                                   width: chipW, height: LittleProfileChip.height)
        puzzle.frame = NSRect(x: pillW - 2 - Self.puzzleBox, y: 2, width: Self.puzzleBox, height: Self.puzzleBox)
        // Centred over the whole pill, clear of the chip and the puzzle piece; edited, as wide as its URL needs.
        let placed = ToolbarAddressPlacement.frame(shown: address.width(fitting: max(0, pillW - leading - trailing - 28)),
                                                   full: address.editingWidth, editing: address.isEditing, barWidth: pillW,
                                                   leftEnd: leading, rightStart: pillW - trailing, copyWidth: address.copyWidth)
        address.frame = NSRect(x: placed.x, y: 1, width: placed.width, height: ch - 2)
    }

    /// The puzzle piece's centre across the strip.
    var puzzleMidX: CGFloat {
        layoutSubtreeIfNeeded()
        return pill.frame.minX + puzzle.frame.midX
    }

    // MARK: The address

    var isEditingAddress: Bool { address.isEditing }

    /// The address edited where it reads, all of it selected, as the browser window's toolbar edits it.
    func beginEditingAddress() { address.beginEditing() }

    /// The pill on screen and where the command bar over it types (ToolbarAddressPanel): the glyph and the address from the
    /// pill's left end, in the address's font.
    var addressBarOnScreen: (pill: NSRect, input: CommandBarDeveloperInput)? {
        layoutSubtreeIfNeeded()
        guard let window, !address.isHidden, let parts = address.addressParts else { return nil }
        let start = address.convert(address.bounds, to: nil).minX - 8
        return (window.convertToScreen(pill.convert(pill.bounds, to: nil)),
                CommandBarDeveloperInput(glyphCenterX: parts.icon.midX - start,
                                         textX: parts.text.minX + SidebarText.inset - address.notSecureWidth - start,
                                         glyph: parts.image, glyphTint: parts.tint, topRadius: Self.pillRadius,
                                         inputHeight: pill.bounds.height, font: parts.font))
    }

    // MARK: Swipes

    private var swipe = LittleBarSwipe()

    /// Two fingers across the bar go back or forward, as over the page, where Chromium's history
    /// swipe takes them (#495, bensk). It needs System Settings' "Swipe between pages" on two fingers,
    /// as Chromium's does.
    override func scrollWheel(with event: NSEvent) {
        guard event.hasPreciseScrollingDeltas, NSEvent.isSwipeTrackingFromScrollEventsEnabled else {
            super.scrollWheel(with: event)
            return
        }
        switch event.phase {
        case .mayBegin, .began:
            swipe.begin()
            if event.phase == .began, swipe.move(dx: event.scrollingDeltaX, dy: event.scrollingDeltaY,
                                                 inverted: event.isDirectionInvertedFromDevice) { return }
        case .changed:
            if swipe.move(dx: event.scrollingDeltaX, dy: event.scrollingDeltaY, inverted: event.isDirectionInvertedFromDevice) { return }
        case .ended, .cancelled:
            if let direction = swipe.end(cancelled: event.phase == .cancelled) {
                actions.swipe(direction)
                return
            }
        default: break
        }
        super.scrollWheel(with: event)
    }

    // MARK: Clicks

    /// What is at `p`, in the strip's own coordinates: what the pointer hovers, and what a click there does.
    func target(at p: NSPoint) -> LittleHover {
        if navButton(at: p) != nil { return .nav }
        if openButton.frame.contains(p) {
            return !chevronPart.isHidden && chevronPart.frame.contains(openButton.convert(p, from: self)) ? .chevron : .open
        }
        guard pill.frame.contains(p) else { return .none }
        let q = pill.convert(p, from: self)
        if !puzzle.isHidden, puzzle.frame.contains(q) { return .puzzle }
        return !profileChip.isHidden && profileChip.frame.contains(q) ? .profile : .pill
    }

    private func navButton(at p: NSPoint) -> ToolbarGlyphButton? {
        guard p.y >= nav[.back]!.frame.minY, p.y < nav[.back]!.frame.maxY else { return nil }
        return LittleNavButtons.button(at: p.x, refresh: !nav[.refresh]!.isHidden).flatMap { nav[$0] }
    }

    /// The browser window's own control at `p`, which takes its presses itself.
    private func sharedControl(at p: NSPoint) -> NSView? {
        if let button = navButton(at: p) { return button }
        return !address.isHidden && address.frame.contains(pill.convert(p, from: self)) ? address : nil
    }

    /// Clicks come to the strip, which passes them on: AppKit asks the view hit about the first click over another app, and
    /// the shared controls turn it down. The address takes its own while it is edited, and the profile indicator its press.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        if address.isEditing, hit.isDescendant(of: address) { return hit }
        // A long profile name can extend under the puzzle piece.
        return hit === profileChip && target(at: convert(point, from: superview)) == .profile ? hit : self
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var mouseDownCanMoveWindow: Bool {
        guard let window else { return true }
        return target(at: convert(window.mouseLocationOutsideOfEventStream, from: nil)) == .none
    }

    /// The press the strip has seen, and the shared control it went to.
    private var press: (seen: Bool, control: NSView?) = (false, nil)

    /// Presses on the empty strip move the window before they get here (mouseDownCanMoveWindow).
    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        // A press on another control puts the address back, as Escape does.
        if address.isEditing, target(at: p) != .pill { address.endEditing(commit: false) }
        press = (true, sharedControl(at: p))
        press.control?.mouseDown(with: event)
    }

    override func mouseDragged(with event: NSEvent) { press.control?.mouseDragged(with: event) }

    override func mouseUp(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let (seen, control) = press
        press = (false, nil)
        if let control { control.mouseUp(with: event); return }
        // NSPanel keeps the press that brings OpenBrowser forward, and its release comes alone: that is the click.
        if !seen, let control = sharedControl(at: p) {
            control.mouseDown(with: event)
            control.mouseUp(with: event)
            return
        }
        switch target(at: p) {
        case .open: if !state.url.isEmpty { actions.promote(nil) }
        case .chevron: actions.togglePopup()
        case .puzzle: actions.toggleExtensions()
        case .pill: if !address.isEditing { actions.editAddress() }
        case .none, .nav, .profile: break
        }
    }

    // MARK: Debug

    /// For `openbrowser://debug?littleShown`: whether the strip is drawn as light, the traffic lights' appearance, the
    /// address's colour, the strip's gradient ends and the space name's colour as drawn (#549), "Not secure" and the
    /// address's host.
    var debugReadout: String {
        func hex(_ c: Any?) -> String {
            guard let c, CFGetTypeID(c as CFTypeRef) == CGColor.typeID else { return "-" }
            return NSColor(cgColor: c as! CGColor).map { Color(nsColor: $0).hexString } ?? "-"
        }
        let label = openLabel.attributedStringValue
        let name = label.length > 0 ? label.attribute(.foregroundColor, at: label.length - 1, effectiveRange: nil) as? NSColor : nil
        let lights = window?.standardWindowButton(.closeButton)?.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
        return "light=\(tones?.light == true ? 1 : 0) buttons=\(lights == .aqua ? "light" : lights == .darkAqua ? "dark" : "-") "
            + "text=\(Color(nsColor: address.shownInk).hexString) "
            + "gradient=\(hex(gradient.colors?.first))-\(hex(gradient.colors?.last)) name=\(name.map { Color(nsColor: $0).hexString } ?? "-") "
            + "padlock=\(address.showsNotSecure ? 1 : 0) address=\(host)"
    }

    /// For `openbrowser://debug?littleExtensions`: the profile indicator's x and width in the pill (- when hidden), the
    /// lock before the address, and the puzzle piece's x (#1157). Nothing else has had the indicator's slot since the
    /// magnifier went.
    var debugAccessory: String {
        layoutSubtreeIfNeeded()
        let chip = profileChip.isHidden ? "-" : "\(Int(profileChip.frame.minX)),\(Int(profileChip.frame.width))"
        return "chip=\(chip) slot=none labelPadlock=\(address.showsNotSecure ? 1 : 0) "
            + "chipLeftOfAddress=\(!profileChip.isHidden && profileChip.frame.maxX <= address.frame.minX ? 1 : 0) "
            + "puzzleX=\(puzzle.isHidden ? "-" : "\(Int(puzzle.frame.midX))")"
    }

    /// For `openbrowser://debug?littleNav`: whether Back and Forward work, where the pill starts, whether a press on Back
    /// would move the window instead (it must not: the mouse up would never reach it), and what a narrow strip gave up.
    var debugNav: String {
        layoutSubtreeIfNeeded()
        let back = nav[.back]!, refresh = nav[.refresh]!
        let moves = target(at: NSPoint(x: back.frame.midX, y: back.frame.midY)) == .none
        let glyph = refresh.isHidden ? "hidden" : refresh.debugSymbol == SidebarSymbols.refresh(.stop) ? "stop" : "reload"
        return "back=\(back.debugEnabled ? 1 : 0) pillX=\(Int(pill.frame.minX)) pressMoves=\(moves ? 1 : 0) "
            + "forward=\(nav[.forward]!.debugEnabled ? 1 : 0) refresh=\(glyph) open=\(badge.isHidden ? "short" : "full")"
    }

    /// For `openbrowser://debug?littleGlyphs`: the weights the puzzle piece and the copy-link glyph are drawn in (PR #1905).
    var debugGlyphs: String { "puzzle=\(puzzle.weight.rawValue) link=\(ToolbarComposition.glyphWeight(for: .copyURL).rawValue)" }

    /// For `openbrowser://debug?littleAddress`: the text being edited, nil at rest, and what the address reads.
    var debugAddressText: String? { address.editingText }
    var debugAddressContrast: Double { address.debugSelectionContrast }
    var debugAddressShows: String { address.isHidden ? "" : address.shownText }
    func debugAddressType(_ text: String, commit: Bool) { _ = address.debugType(text, commit: commit) }

    /// A press and its release on a part of the strip, to whatever a pointer there reaches: ← → ↻ ("back", "forward",
    /// "refresh"), "address" (its text) or "pill" (the empty part after it), "puzzle", and "open" ("Open in"'s name, left of
    /// its ⌄). `press` false: the release alone. False: the part isn't there.
    func debugClick(_ part: String, press: Bool = true) -> Bool {
        layoutSubtreeIfNeeded()
        func centre(_ v: NSView) -> NSPoint? { v.isHidden || v.frame.width <= 0 ? nil : convert(NSPoint(x: v.bounds.midX, y: v.bounds.midY), from: v) }
        let at: NSPoint? = switch part {
        case "back": centre(nav[.back]!)
        case "forward": centre(nav[.forward]!)
        case "refresh": centre(nav[.refresh]!)
        case "address": centre(address)
        case "pill": centre(address).map { NSPoint(x: pill.frame.minX + address.frame.maxX + 6, y: $0.y) }
        case "puzzle": centre(puzzle)
        case "open": centre(openPart).map { NSPoint(x: openButton.frame.minX + 12, y: $0.y) }
        default: nil
        }
        guard let at, let window, let superview, let hit = hitTest(convert(at, to: superview)) else { return false }
        func event(_ type: NSEvent.EventType) -> NSEvent? {
            NSEvent.mouseEvent(with: type, location: convert(at, to: nil), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                               windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 0)
        }
        guard let down = event(.leftMouseDown), let up = event(.leftMouseUp) else { return false }
        if press { hit.mouseDown(with: down) }
        hit.mouseUp(with: up)
        return true
    }
}

/// Arc's ProfileIndicatorView in the Little Arc's address field (URLField.Accessory.profileIndicator):
/// the profile smiley ("archie"), the profile's name and a chevron, as it opens the profile menu, on
/// ProfileIndicatorBackgroundColor (dark: white at 31/255). Sized like the profile pill in Arc's tips.
final class LittleProfileChip: AccessibleControlView {
    static let height: CGFloat = 22
    private let face = ProfileAvatarView(frame: NSRect(x: 6, y: 4, width: 14, height: 14))
    private let label = NSTextField.sidebarLabel(size: 11, weight: .medium)
    private let chevron = NSImageView()
    private static let font = NSFont.systemFont(ofSize: 11, weight: .medium)
    var name = "" {
        didSet {
            guard name != oldValue else { return }
            label.stringValue = name
            axName = name.isEmpty ? "" : ControlAccessibility.littleProfileName(name)
            needsLayout = true
        }
    }
    var hovered = false { didSet { paint() } }
    /// The strip's colours: white at 31/255 on a dark strip as Arc draws it, black on a light one.
    var tones: LittleChromeTones? { didSet { paint() } }

    private func paint() {
        guard let tones else { return }
        layer?.backgroundColor = NSColor(hovered ? tones.chipHover : tones.chip).cgColor
        let ink = NSColor(hovered ? tones.iconHot : tones.text)
        label.textColor = ink
        face.ink = ink
        chevron.contentTintColor = ink
    }

    var fittingWidth: CGFloat {
        let textW = ceil((name as NSString).size(withAttributes: [.font: Self.font]).width)
        return 6 + 14 + 3 + textW + 4 + 8 + 6
    }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 60, height: Self.height))
        wantsLayer = true
        layer?.cornerRadius = Self.height / 2
        label.font = Self.font
        label.lineBreakMode = .byClipping
        chevron.image = SidebarSymbols.image("chevron.down", size: 8, weight: .bold)
        chevron.imageScaling = .scaleNone
        addSubview(face)
        addSubview(label)
        addSubview(chevron)
        hovered = false
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    // The face, name and chevron all open the menu on press. NSMenu tracks the release.
    // Don't pass a leftover mouseUp to the address pill.
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) { _ = axPress() }
    override func mouseUp(with event: NSEvent) {}

    override func layout() {
        super.layout()
        let textW = ceil((name as NSString).size(withAttributes: [.font: Self.font]).width)
        let th = ceil(label.intrinsicContentSize.height)
        label.frame = NSRect(x: 6 + 14 + 3 - SidebarText.inset, y: (Self.height - th) / 2, width: textW + 2 * SidebarText.inset, height: th)
        chevron.frame = NSRect(x: 6 + 14 + 3 + textW + 4, y: 0, width: 8, height: Self.height)
    }
}

/// Icon in the pill: 26pt hover square, brighter glyph.
private final class LittleIconView: AccessibleControlView {
    private let glyph = NSImageView()
    /// The weight its glyph is drawn in.
    let weight: ToolbarComposition.GlyphWeight
    var hovered = false { didSet { paint() } }
    var tones: LittleChromeTones? { didSet { paint() } }
    private func paint() {
        guard let tones else { return }
        glyph.contentTintColor = NSColor(hovered ? tones.iconHot : tones.icon)
        layer?.backgroundColor = hovered ? NSColor(tones.iconHover).cgColor : nil
    }

    init(symbol: String, size: CGFloat, weight: ToolbarComposition.GlyphWeight) {
        self.weight = weight
        super.init(frame: NSRect(x: 0, y: 0, width: 26, height: 26))
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.cornerCurve = .continuous
        glyph.image = SidebarSymbols.image(symbol, size: size, weight: weight.nsWeight)
        glyph.imageScaling = .scaleNone
        glyph.frame = bounds
        glyph.autoresizingMask = [.width, .height]
        addSubview(glyph)
        Self.hideFromAccessibility(glyph)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Arc's LittleBrowserMoveMenu (`LittleMoveMenu`): "Search Spaces…" with a chevron-up button, then
/// one 46 pt row per space (a 26 pt tile with the emoji on the space colour) in a list that
/// scrolls past 350 pt, or "No results". The space "Open in" names leads, highlighted.
@MainActor
final class LittleSpacesPopup: NSView, NSTextFieldDelegate {
    private let state: LittleWindowState
    private let store: SidebarStore
    private let onPick: (UUID) -> Void
    private let onClose: () -> Void
    private let field = NSTextField()
    private let close = NSView()
    private let divider = NSView()
    private let scroll = NSScrollView()
    private let listView = FlippedView()
    private let empty = NSTextField.sidebarLabel(size: 13)
    private var rows: [NSView] = []
    private var list: [Space] = []
    /// "<space>:<tile>/<icon>" for each row whose space has an icon, for the debug readout.
    private var iconColors: [String] = []
    private var selected = 0 { didSet { refreshSelection(); revealSelected() } }
    private var revealOnLayout = true
    /// The strip's colours as the menu opens: Arc's light menu under a light strip, its navy one under a
    /// dark strip.
    private let tones: LittleChromeTones

    init(state: LittleWindowState, store: SidebarStore, onPick: @escaping (UUID) -> Void, onClose: @escaping () -> Void) {
        self.state = state
        self.store = store
        self.onPick = onPick
        self.onClose = onClose
        tones = state.chromeTones(store: store)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor(tones.button).cgColor
        layer?.cornerRadius = LittleMoveMenu.cornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = LittleMoveMenu.border
        layer?.borderColor = NSColor(tones.buttonBorder).cgColor
        let h = LittleMoveMenu.headerHeight
        let glass = NSImageView(frame: NSRect(x: 16, y: 0, width: 14, height: h))
        glass.image = SidebarSymbols.image("magnifyingglass", size: 13, weight: .medium)
        glass.contentTintColor = NSColor(tones.menuGlyph)
        glass.imageScaling = .scaleNone
        addSubview(glass)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 13)
        field.textColor = tones.light ? NSColor(tones.menuTitle) : NSColor.white.withAlphaComponent(0.9)
        // Arc 1.172 types three periods here (docs/arc-reverse-engineering.md); OpenBrowser's placeholders all end in "…".
        field.placeholderAttributedString = NSAttributedString(string: "Search Spaces…", attributes: [
            .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor(tones.menuPlaceholder)])
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.delegate = self
        addSubview(field)
        // Arc 1.172.1: a plain ∧ after an 18 pt rule (1.168 had a filled 28 pt button).
        divider.wantsLayer = true
        divider.layer?.backgroundColor = NSColor(tones.buttonBorder).cgColor
        addSubview(divider)
        let up = NSImageView(frame: NSRect(x: 0, y: 0, width: 16, height: 16))
        up.image = SidebarSymbols.image("chevron.up", size: 11, weight: .semibold)
        up.contentTintColor = NSColor(tones.menuGlyph)
        up.imageScaling = .scaleNone
        close.addSubview(up)
        addSubview(close)
        scroll.drawsBackground = false
        scroll.contentView.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.verticalScrollElasticity = .allowed
        scroll.documentView = listView
        addSubview(scroll)
        empty.stringValue = L10n.tr("No results")
        empty.alignment = .center
        empty.textColor = NSColor(tones.menuGlyph)
        addSubview(empty)
        rebuild()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(field)
    }

    private func rebuild() {
        let q = field.stringValue.trimmingCharacters(in: .whitespaces).lowercased()
        let spaces = LittleMoveMenu.order(store.orderedSpaces.map(\.id), target: state.targetSpaceID).compactMap(store.space)
        list = q.isEmpty ? spaces : spaces.filter { $0.title.lowercased().contains(q) }
        rows.forEach { $0.removeFromSuperview() }
        iconColors = []
        let rh = LittleMoveMenu.rowHeight, ts = LittleMoveMenu.tileSize
        rows = list.map { s in
            let row = FlippedView()
            row.wantsLayer = true
            let tile = NSView(frame: NSRect(x: LittleMoveMenu.tileX, y: (rh - ts) / 2, width: ts, height: ts))
            tile.wantsLayer = true
            tile.layer?.cornerRadius = LittleMoveMenu.tileRadius
            tile.layer?.cornerCurve = .continuous
            let fill = s.theme.shown.accent ?? s.theme.shown.colors.first ?? "#888888"
            tile.layer?.backgroundColor = NSColor(hex: fill).cgColor
            // Arc 1.172.1: a 12 pt emoji, centred (a 🍎 12.5 pt wide in the 26 pt tile).
            let emoji = NSTextField.sidebarLabel(size: 12)
            emoji.stringValue = s.emoji
            emoji.alignment = .center
            emoji.frame = NSRect(x: -SidebarText.inset, y: (ts - 15) / 2 + 1, width: ts + 2 * SidebarText.inset, height: 15)
            tile.addSubview(emoji)
            if let image = SpaceIconImage.glyph(for: s, points: 11) {
                let glyph = NSImageView(frame: NSRect(x: 0, y: 0, width: ts, height: ts))
                glyph.image = image
                glyph.imageScaling = .scaleNone
                let icon = LittleMoveMenu.iconColor(onTile: fill)
                glyph.contentTintColor = NSColor(icon)
                iconColors.append(String(format: "%@:%@/#%02X%02X%02X", s.title, fill, Int((icon.r * 255).rounded()),
                                         Int((icon.g * 255).rounded()), Int((icon.b * 255).rounded())))
                tile.addSubview(glyph)
            }
            row.addSubview(tile)
            let title = NSTextField.sidebarLabel(size: LittleMoveMenu.titleSize, weight: .semibold)
            title.stringValue = s.title
            title.textColor = NSColor(tones.menuTitle)
            let tx = LittleMoveMenu.textX
            title.frame = NSRect(x: tx - SidebarText.inset, y: (rh - 16) / 2,
                                 width: LittleMoveMenu.width - tx - 14 + 2 * SidebarText.inset, height: 16)
            row.addSubview(title)
            listView.addSubview(row)
            return row
        }
        empty.isHidden = !list.isEmpty
        // The menu grows and shrinks with the list, its top edge where it was.
        if let panel = window as? LittlePopupPanel {
            let f = panel.menuFrame, h = LittleMoveMenu.frame(rows: list.count, in: .zero).height
            if f.height != h { panel.menuFrame = NSRect(x: f.minX, y: f.maxY - h, width: f.width, height: h) }
        }
        needsLayout = true
        refreshSelection()
    }

    private func refreshSelection() {
        for (i, r) in rows.enumerated() {
            r.layer?.backgroundColor = i == selected ? NSColor(tones.buttonHover).cgColor : nil
        }
    }

    /// Scrolls the list so the selected row is whole (arrow keys past the visible rows).
    private func revealSelected() {
        guard rows.indices.contains(selected) else { return }
        let clip = scroll.contentView
        let y = LittleMoveMenu.scrollOffset(showing: selected, from: clip.bounds.minY, rows: rows.count)
        guard y != clip.bounds.minY else { return }
        clip.scroll(to: NSPoint(x: 0, y: y))
        scroll.reflectScrolledClipView(clip)
    }

    override func layout() {
        super.layout()
        let h = LittleMoveMenu.headerHeight, w = bounds.width
        // Measured from the menu's right edge: the ∧ centred 22 pt in, the rule 38 pt in.
        close.frame = NSRect(x: w - 22 - 8, y: (h - 16) / 2, width: 16, height: 16)
        divider.frame = NSRect(x: w - 38, y: (h - 18) / 2, width: 1, height: 18)
        let fx = LittleMoveMenu.textX
        let fh = ceil(field.intrinsicContentSize.height)
        field.frame = NSRect(x: fx - SidebarText.inset, y: (h - fh) / 2, width: divider.frame.minX - 8 - fx + 2 * SidebarText.inset, height: fh)
        let rh = LittleMoveMenu.rowHeight
        scroll.frame = NSRect(x: 0, y: h, width: w, height: max(0, bounds.height - h))
        listView.frame = NSRect(x: 0, y: 0, width: w, height: CGFloat(rows.count) * rh)
        for (i, r) in rows.enumerated() {
            r.frame = NSRect(x: 0, y: CGFloat(i) * rh, width: w, height: rh)
        }
        empty.frame = NSRect(x: -SidebarText.inset, y: h + (LittleMoveMenu.noResultsHeight - 16) / 2, width: w + 2 * SidebarText.inset, height: 16)
        if revealOnLayout { revealOnLayout = false; revealSelected() }
    }

    // MARK: Debug (openbrowser://debug?littleMenu=…)

    /// rows, the first row, the highlighted one, how far the list is scrolled, whether the
    /// highlighted row is whole in view, and each space icon's tile and colour.
    var debugState: String {
        layoutSubtreeIfNeeded()
        let clip = scroll.contentView.bounds
        let shown = rows.indices.contains(selected) && clip.contains(rows[selected].frame)
        let name = { (i: Int) in self.list.indices.contains(i) ? self.list[i].title : "-" }
        return String(format: "rows=%d first=%@ selected=%@ scroll=%.0f inView=%d empty=%d", list.count, name(0), name(selected),
                      clip.minY, shown ? 1 : 0, empty.isHidden ? 0 : 1)
            + " fill=\(Color(tones.button).hexString) names=\(Color(tones.menuTitle).hexString)"
            + (iconColors.isEmpty ? "" : " icons=" + iconColors.joined(separator: ","))
    }

    func debugMove(down n: Int) {
        for _ in 0..<n where !list.isEmpty { selected = (selected + 1) % list.count }
    }

    func debugType(_ text: String) {
        field.stringValue = text
        controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
    }

    // MARK: Keys and pointer

    func controlTextDidChange(_ obj: Notification) {
        rebuild()
        layoutSubtreeIfNeeded()
        selected = 0
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):
            if list.indices.contains(selected) { onPick(list[selected].id) }
        case #selector(NSResponder.cancelOperation(_:)):
            onClose()
        case #selector(NSResponder.moveDown(_:)):
            if !list.isEmpty { selected = (selected + 1) % list.count }
        case #selector(NSResponder.moveUp(_:)):
            if !list.isEmpty { selected = (selected - 1 + list.count) % list.count }
        default:
            return false
        }
        return true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for t in trackingAreas where t.owner === self { removeTrackingArea(t) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }

    /// The row under the pointer, if it is over the visible list.
    private func row(at event: NSEvent) -> Int? {
        guard scroll.frame.contains(convert(event.locationInWindow, from: nil)) else { return nil }
        let p = listView.convert(event.locationInWindow, from: nil)
        return rows.firstIndex { $0.frame.contains(p) }
    }

    override func mouseMoved(with event: NSEvent) {
        if let i = row(at: event), i != selected { selected = i }
    }

    /// Clicks on the list land here (the rows only draw); its scroller keeps its own.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        if let hit, hit !== scroll, hit.isDescendant(of: scroll), !(hit is NSScroller) { return self }
        return hit
    }

    override func scrollWheel(with event: NSEvent) {
        if scroll.frame.contains(convert(event.locationInWindow, from: nil)) { scroll.scrollWheel(with: event) }
    }

    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        if close.frame.contains(convert(event.locationInWindow, from: nil)) { onClose(); return }
        if let i = row(at: event), list.indices.contains(i) { onPick(list[i].id) }
    }
}
