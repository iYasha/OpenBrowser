import AppKit

/// A control OpenBrowser draws itself (a glyph, the Little Window's pill parts, the dock's Library) as VoiceOver and
/// Full Keyboard Access see an NSButton: an element with the button role, a name and a press. Plain NSViews were
/// invisible to VoiceOver, which read their glyph's SF Symbol name ("image") and couldn't press it. AgentPill and the
/// + menu's rows were already built this way. The name is the control's tooltip without its shortcut
/// (OpenBrowserCore ControlAccessibility.name); no name, no element.
class AccessibleControlView: NSView {
    /// What VoiceOver calls the control. Empty: it isn't an element (decoration, or a control with nothing to say).
    var axName = "" { didSet { if axName != oldValue { NSAccessibility.post(element: self, notification: .titleChanged) } } }
    /// What VoiceOver's press does; returns false while it can't (a disabled control).
    var axPress: () -> Bool = { false }
    /// False dims it for VoiceOver as it is drawn dimmed.
    var axEnabled = true

    /// Sets the name from a tooltip, "Copy URL (⇧⌘C)" → "Copy URL".
    func setAXName(help: String) { axName = ControlAccessibility.name(help: help) }

    /// Keeps an image view inside a control out of VoiceOver: it read the symbol's own name ("Text Formatting",
    /// "Add") from the image view's cell, even with no description.
    static func hideFromAccessibility(_ image: NSImageView) {
        image.setAccessibilityElement(false)
        image.cell?.setAccessibilityElement(false)
    }

    override func isAccessibilityElement() -> Bool { !axName.isEmpty }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { axName.isEmpty ? nil : axName }
    override func isAccessibilityEnabled() -> Bool { axEnabled }
    override func accessibilityPerformPress() -> Bool { axEnabled && axPress() }
}

/// What VoiceOver finds in a window, walked as it walks it (not into a page, which is the site's own), for
/// openbrowser://debug?axAudit (F4): every button by name, and what a VoiceOver user can't use. A button without a name,
/// or a glyph read as an image outside any button (a control VoiceOver can see but not press), is a finding.
@MainActor
enum AccessibilityAudit {
    struct Element {
        var role: String
        var name: String
        /// The view it belongs to, for a finding: its class.
        var owner: String
        var inButton: Bool
        var selected = false
    }

    /// Chromium's page views (their tree is the page's) and its own views' root, which holds Chrome's toolbar that
    /// OpenBrowser never shows.
    private static let pageViews: Set<String> = ["WebContentsViewCocoa", "RenderWidgetHostViewCocoa", "BridgedContentView"]

    static func elements(in window: NSWindow) -> [Element] {
        var out: [Element] = []
        walk(window, inButton: false, depth: 0, into: &out)
        return out
    }

    private static func walk(_ root: Any, inButton: Bool, depth: Int, into out: inout [Element]) {
        guard depth < 80, let node = root as? NSAccessibilityProtocol else { return }
        for child in node.accessibilityChildren() ?? [] {
            if let v = child as? NSView, pageViews.contains(NSStringFromClass(type(of: v))) { continue }
            // A child window (Chrome's own browser window, a panel) is a window of its own.
            if child is NSWindow { continue }
            guard let e = child as? NSAccessibilityProtocol else { continue }
            if let v = child as? NSView, v.isHiddenOrHasHiddenAncestor { continue }
            let role = e.accessibilityRole()?.rawValue ?? ""
            out.append(Element(role: role, name: name(of: e), owner: owner(of: child), inButton: inButton,
                               selected: e.isAccessibilitySelected()))
            walk(child, inButton: inButton || role == NSAccessibility.Role.button.rawValue, depth: depth + 1, into: &out)
        }
    }

    /// The window's own buttons, which VoiceOver names by their subrole ("close button").
    private static let namedBySubrole: Set<NSAccessibility.Subrole> = [.closeButton, .minimizeButton, .zoomButton, .fullScreenButton,
                                                                       .toolbarButton]

    private static func name(of e: NSAccessibilityProtocol) -> String {
        for s in [e.accessibilityLabel(), e.accessibilityTitle(), e.accessibilityValue() as? String] {
            if let s, !s.isEmpty { return s }
        }
        if let sub = e.accessibilitySubrole(), namedBySubrole.contains(sub) { return e.accessibilityRoleDescription() ?? sub.rawValue }
        return ""
    }

    private static func owner(of e: Any) -> String {
        if let v = e as? NSView { return NSStringFromClass(type(of: v)) }
        if let c = e as? NSCell, let v = c.controlView { return NSStringFromClass(type(of: v.superview ?? v)) }
        return NSStringFromClass(type(of: e as AnyObject))
    }

    /// "ax audit <label>: buttons=<n> unnamed=<owner,…|none> bare=<"name"@owner,…|none>", then
    /// "ax buttons <label>: "Go Back", "Go Forward", …".
    static func readout(_ window: NSWindow, label: String) -> [String] {
        let all = elements(in: window)
        let buttons = all.filter { $0.role == NSAccessibility.Role.button.rawValue }
        let unnamed = buttons.filter { $0.name.isEmpty }.map(\.owner)
        let bare = all.filter { $0.role == NSAccessibility.Role.image.rawValue && !$0.inButton }.map { "\"\($0.name)\"@\($0.owner)" }
        func list(_ l: [String]) -> String { l.isEmpty ? "none" : l.joined(separator: ",") }
        return ["ax audit \(label): buttons=\(buttons.count) unnamed=\(list(unnamed)) bare=\(list(bare))",
                "ax buttons \(label): " + buttons.map { "\"\($0.name)\"" + ($0.selected ? " selected" : "") }.joined(separator: ", ")]
    }

    /// Every element, as Accessibility Inspector lists them: "ax tree <label>: role "name"@owner | …".
    static func tree(_ window: NSWindow, label: String) -> String {
        "ax tree \(label): " + elements(in: window).map { "\($0.role.replacingOccurrences(of: "AX", with: "")) \"\($0.name)\"@\($0.owner.split(separator: ".").last ?? "")"
            + ($0.selected ? " selected" : "") }.joined(separator: " | ")
    }
}

extension NSEvent {
    /// What this key does in a popover (OpenBrowserCore ControlAccessibility.popoverKey): Return the primary button, Esc
    /// closes.
    var popoverKey: ControlAccessibility.PopoverKey? {
        ControlAccessibility.popoverKey(keyCode: keyCode,
                                        modifiers: KeyChord.Modifiers(rawValue: modifierFlags.intersection(.deviceIndependentFlagsMask).rawValue))
    }
}

/// Return and Esc in a popover whose buttons are drawn views (Translate, Capture in Portrait Mode): its content view
/// takes the keys once it is in its window, so they reach it with no button focused, and a focused button hands them
/// on (F4). Notify Me's field already answered them.
@MainActor
enum PopoverKeys {
    static func takeKeys(_ view: NSView) {
        DispatchQueue.main.async { [weak view] in
            guard let view, let w = view.window else { return }
            if let r = w.firstResponder as? NSView, r.isDescendant(of: view) { return }
            w.makeFirstResponder(view)
        }
    }

    /// Scenarios: Return or Esc as macOS hands a key to the popover's window, to its first responder.
    static func debugPress(_ key: String, in view: NSView) -> Bool {
        guard let w = view.window else { return false }
        let (code, chars): (UInt16, String) = key == "escape" ? (53, "\u{1b}") : (36, "\r")
        guard let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                       windowNumber: w.windowNumber, context: nil, characters: chars, charactersIgnoringModifiers: chars,
                                       isARepeat: false, keyCode: code) else { return false }
        w.sendEvent(e)
        return true
    }
}
