import AppKit
import OpenBrowserCore

/// A page's permission request, asked in OpenBrowser's one prompt (`PermissionPromptView`). In a browser window it hangs
/// from the address field's site controls in AppKit's popover, as Arc 1.174's does (#943). Where they don't show (a Little
/// Window, a hidden sidebar) the same prompt sits on `PermissionCardView` over the page's top left corner, 12 pt in from
/// both edges, where Arc 1.172.2 floated its card (#371). Neither is a sheet: the page, the tabs and the rest of the
/// window stay usable while it is up, where OpenBrowser's sheet blocked the whole window until it was answered.
///
/// The card sits in a borderless child panel of the page's window, so it shows over a page that
/// lives in a window of its own too, and it follows the page when the window or the page moves.
@MainActor
final class PermissionPopover: NSObject, NSPopoverDelegate {
    /// The question asked (`PermissionPrompt.question`): what the logs and the readout name.
    let title: String
    let actions = DialogActions([DialogAction("Allow"), DialogAction("Not Now", role: .cancel)])
    private let origin: String
    private let kinds: UInt
    private var popover: NSPopover?
    private(set) var prompt: PermissionPromptView?
    private var anchor = NSRect.zero
    /// Runs once the prompt is down, whichever way (#943: the sidebar field lets go of its buttons).
    var onEnd: (() -> Void)?
    private var completion: ((NSApplication.ModalResponse) -> Void)?
    private var panel: NSPanel?
    private weak var page: NSView?
    private var pageRect = NSRect.zero
    private var observers: [NSObjectProtocol] = []
    private(set) var card: PermissionCardView?

    /// How far the card sits in from the page's top left corner.
    static let inset: CGFloat = 12
    /// Room around the card for its shadow.
    private static let margin: CGFloat = 24

    /// The cards up, for scenarios and for ordering the window's child panels. Held, so that whatever becomes of who
    /// asked, a card on screen has someone behind its buttons: held weakly, one left up answered no click.
    private static var showing: [PermissionPopover] = []

    /// `origin` asks for `kinds` (OpenBrowserCEF's bits). Allow answers `.alertFirstButtonReturn`, Not Now the second.
    init(origin: String, kinds: UInt) {
        self.origin = origin
        self.kinds = kinds
        title = PermissionPrompt.question(origin: origin, kinds: kinds)
    }

    /// Arc 1.174 in a browser window (#943): the prompt hangs from the address field's site controls (`anchor`, on
    /// screen), in AppKit's popover with its arrow, and leaves the window key; the card stays for a page without
    /// them (a Little Window, a hidden sidebar). `completion` as for the card.
    func present(from anchor: NSRect, in window: NSWindow, completion: @escaping (NSApplication.ModalResponse) -> Void) {
        guard let content = window.contentView else { completion(.abort); return }
        self.completion = completion
        self.anchor = anchor
        let view = PermissionPromptView(origin: origin, kinds: kinds, actions: actions.buttons) { [weak self] index in
            self?.finish(index)
        }
        prompt = view
        let controller = NSViewController()
        controller.view = view
        let p = NSPopover()
        p.contentViewController = controller
        p.contentSize = view.fittingSize
        p.behavior = .applicationDefined
        p.delegate = self
        popover = p
        page = content
        let rect = content.convert(window.convertFromScreen(anchor), from: nil)
        p.show(relativeTo: rect, of: content, preferredEdge: content.isFlipped ? .maxY : .minY)
        Self.showing.append(self)
        // The card's line too: what was asked, whichever way (scenarios and web-features read it).
        OpenBrowserLog.note("permission card: \(title)")
        OpenBrowserLog.note("permission popover: \(title)")
    }

    func popoverDidClose(_ notification: Notification) {
        // AppKit took it down (its window closed): unanswered.
        if popover != nil { end(.abort) }
    }

    var isUp: Bool { completion != nil }

    /// The card in the top left corner of `rect` (the page's area in `view`); `completion` gets
    /// `.alertFirstButtonReturn` and on for the button pressed, or `.abort` when AppKit took the
    /// card down unanswered (its page left the window).
    func present(relativeTo rect: NSRect, of view: NSView, completion: @escaping (NSApplication.ModalResponse) -> Void) {
        guard let window = view.window else { completion(.abort); return }
        self.completion = completion
        page = view
        pageRect = rect
        let card = PermissionCardView(origin: origin, kinds: kinds, actions: actions.buttons) { [weak self] index in self?.finish(index) }
        self.card = card
        let p = PermissionCardPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.isMovable = false
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.becomesKeyOnlyIfNeeded = true
        p.animationBehavior = .none
        // No appearance of its own: the app's (the Mac's, or View ▸ Appearance), as the browser window's popover. The
        // Little Window's own is always Dark for its chrome, so the card doesn't take the page window's.
        let host = NSView()
        host.addSubview(card)
        p.contentView = host
        panel = p
        place()
        window.addChildWindow(p, ordered: .above)
        p.orderFront(nil)
        Self.showing.append(self)
        // The page moves with the sidebar, a split's divider and the window's own size.
        view.postsFrameChangedNotifications = true
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSView.frameDidChangeNotification, object: view, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.follow() }
            },
            center.addObserver(forName: NSWindow.didResizeNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.follow() }
            },
            center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.end(.abort) }
            },
        ]
        OpenBrowserLog.note("permission card: \(title)")
    }

    /// Takes the card down as if nothing was chosen: its completion gets `.abort`.
    func close() { end(.abort) }

    private func finish(_ index: Int) {
        end(NSApplication.ModalResponse(rawValue: NSApplication.ModalResponse.alertFirstButtonReturn.rawValue + index))
    }

    private func end(_ response: NSApplication.ModalResponse) {
        for o in observers { NotificationCenter.default.removeObserver(o) }
        observers = []
        Self.showing.removeAll { $0 === self }
        let ended = onEnd
        onEnd = nil
        ended?()
        if let p = popover {
            popover = nil
            p.delegate = nil
            p.close()
        }
        if let panel {
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
        }
        panel = nil
        let done = completion
        completion = nil
        done?(response)
    }

    /// Back over its page's corner, wherever the page is now.
    func follow() {
        guard let page else { return }
        pageRect = page.bounds
        place()
    }

    private func place() {
        guard let panel, let card, let page, let window = page.window else { return }
        let size = card.fittingSize
        let m = Self.margin
        let onScreen = window.convertToScreen(page.convert(pageRect, to: nil))
        let frame = NSRect(x: onScreen.minX + Self.inset - m, y: onScreen.maxY - Self.inset - size.height - m,
                           width: size.width + 2 * m, height: size.height + 2 * m)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        card.frame = NSRect(x: m, y: m, width: size.width, height: size.height)
    }

    /// The window's cards, to keep above its page windows (MainWindowController.raiseOverlayPanels).
    static func panels(over window: NSWindow) -> [NSWindow] {
        showing.compactMap(\.panel).filter { $0.parent === window && $0.isVisible }
    }

    /// How many cards are on screen, whoever still knows of them: a card whose Peek had gone stayed up with nobody
    /// behind its buttons, and `debug` said "none".
    static var panelsShown: Int { NSApp.windows.filter { $0 is PermissionCardPanel && $0.isVisible && $0.alphaValue > 0 }.count }

    /// `openbrowser://debug?permissionCard[=<button>]`: the card up (its question, size and where it sits
    /// on its page), after pressing the named button when one is given.
    static func debug(press button: String?) -> String {
        guard let up = showing.first else { return "permission card: none" }
        if let popover = up.popover, let prompt = up.prompt {
            // Where it hangs: its arrow's side and how far its middle is from the site controls' middle.
            let frame = prompt.window.map { $0.convertToScreen(prompt.convert(prompt.bounds, to: nil)) } ?? .zero
            let side = frame.maxY <= up.anchor.minY + 1 ? "under" : "beside"
            let line = "permission card: popover: \(up.title) (\(Int(prompt.frame.width))x\(Int(prompt.frame.height)) "
                + "\(side) the site controls, \(Int(abs(frame.midX - up.anchor.midX))) pt off their middle; "
                + "key window \(NSApp.keyWindow === prompt.window ? "the popover" : "unchanged"); shown \(popover.isShown ? 1 : 0))"
            guard let button else { return line }
            guard let i = up.actions.buttons.firstIndex(where: { $0.title == button }) else { return line + "; no button \(button)" }
            up.finish(i)
            return line + "; pressed \(button)"
        }
        guard let card = up.card, let page = up.page, let panel = up.panel else { return "permission card: none" }
        let pageOnScreen = page.window.map { $0.convertToScreen(page.convert(page.bounds, to: nil)) } ?? .zero
        let cardOnScreen = panel.convertToScreen(card.frame)
        let at = "\(Int(cardOnScreen.minX - pageOnScreen.minX)),\(Int(pageOnScreen.maxY - cardOnScreen.maxY))"
        let line = "permission card: \(up.title) (\(Int(card.frame.width))x\(Int(card.frame.height)) at \(at) on the page; key window \(NSApp.keyWindow === panel ? "the card" : "unchanged"))"
        guard let button else { return line }
        guard let i = up.actions.buttons.firstIndex(where: { $0.title == button }) else { return line + "; no button \(button)" }
        up.finish(i)
        return line + "; pressed \(button)"
    }
}

/// The card's panel reaches its margin above the card, so on a page right under the menu bar it crosses
/// it, and AppKit moved it down below it: the card sat 2 pt lower than 12 pt from the page's top on a
/// built-in display with a notch (the web-features gate's `permission-card` and `page-permission-prompts`
/// failed there and on GitHub's VM). Its frame is left as asked, as `SplashPanel`'s and the sidebar's are.
/// It can take the keys, which it does only when the prompt is clicked (Return, Esc): ordered in, it leaves the window key.
private final class PermissionCardPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override var canBecomeKey: Bool { true }
}
