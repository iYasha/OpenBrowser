import AppKit

/// The one permission prompt (PermissionPromptView), in the popover and on the card over a page without site
/// controls (PermissionCardView): the host in bold, the request's own symbol in a round badge, Allow in the
/// dialogs' accent and Not Now in ink at 7 %, Return and Esc once it has the keys, Light and Dark. The card was a
/// second, navy layout of its own: "http://127.0.0.1:47127/ wants to …", a square "i" badge and "Click the 🔒 to
/// change this any time" for a lock that isn't on screen.
@main
enum PermissionPromptViewTests {
    private static var checks = 0
    private static let allow = DialogAction("Allow"), notNow = DialogAction("Not Now", role: .cancel)

    @MainActor
    static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        for dark in [false, true] {
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            checkPrompt(dark: dark)
            checkCard(dark: dark)
        }
        checkKeys()
        print("permission prompt: \(checks) checks passed")
    }

    @MainActor
    private static func prompt(_ origin: String, _ kinds: UInt, press: @escaping (Int) -> Void = { _ in }) -> PermissionPromptView {
        PermissionPromptView(origin: origin, kinds: kinds, actions: [allow, notNow], press: press)
    }

    @MainActor
    private static func checkPrompt(dark: Bool) {
        let mode = dark ? "Dark" : "Light"
        let view = prompt("http://127.0.0.1:47127/", 1 << 13)
        view.layoutSubtreeIfNeeded()
        expect(view.fittingSize.width == 236, "\(mode): the prompt is 236 pt wide wherever it shows")
        expect(view.question == "Allow 127.0.0.1:47127 to control and reprogram your MIDI devices?",
               "\(mode): it asks Arc's question with the host, not the origin")
        let labels = textFields(in: view)
        expect(labels.count == 1 + 2, "\(mode): one question and two button titles, no hint line under the buttons")
        expect(!labels.contains { $0.stringValue.contains("Click the") || $0.stringValue.contains("lock") },
               "\(mode): nothing tells people to click a lock that isn't on screen")
        guard let question = labels.first(where: { $0.stringValue == view.question }) else {
            expect(false, "\(mode): the question is shown"); return
        }
        let text = question.attributedStringValue
        let host = (text.string as NSString).range(of: "127.0.0.1:47127")
        expect(isBold(text, at: host.location) && isBold(text, at: host.location + host.length - 1),
               "\(mode): the host is set in bold")
        expect(!isBold(text, at: 0) && !isBold(text, at: text.length - 2), "\(mode): the rest of the question is regular")

        expect(view.symbol == "pianokeys", "\(mode): a MIDI request shows the piano keys, not an info glyph")
        expect(prompt("https://meet.google.com/", 1 | 2).symbol == "camera.fill", "\(mode): a call shows the camera")
        expect(prompt("https://meet.google.com/", 2).symbol == "mic.fill", "\(mode): the microphone shows the mic")
        let badge = view.subviews.first { $0.layer?.cornerRadius == 15 }
        expect(badge?.frame.size == NSSize(width: 30, height: 30), "\(mode): the symbol sits in a 30 pt round badge")

        expect(view.buttons.map(\.title) == ["Not Now", "Allow"], "\(mode): Not Now on the left, Allow on the right")
        let bitmap = draw(view)
        let allowFace = pixel(bitmap, at: NSPoint(x: view.buttons[1].frame.minX + 8, y: view.buttons[1].frame.midY), in: view)
        expect(close(allowFace, (0x32, 0x39, 0xFB, 255)), "\(mode): Allow is the dialogs' accent #3239FB, got \(allowFace)")
        let notNowFace = pixel(bitmap, at: NSPoint(x: view.buttons[0].frame.minX + 8, y: view.buttons[0].frame.midY), in: view)
        let ink = dark ? 255 : 0
        expect(abs(notNowFace.3 - 18) <= 3 && abs(notNowFace.0 - ink) <= 40,
               "\(mode): Not Now is the ink at 7 %, got \(notNowFace)")
    }

    @MainActor
    private static func checkCard(dark: Bool) {
        let mode = dark ? "Dark" : "Light"
        let card = PermissionCardView(origin: "http://127.0.0.1:47127/", kinds: 8, actions: [allow, notNow]) { _ in }
        card.frame = NSRect(origin: .zero, size: card.fittingSize)
        card.layoutSubtreeIfNeeded()
        let prompts = card.subviews.flatMap { [$0] + $0.subviews }.compactMap { $0 as? PermissionPromptView }
        expect(prompts.count == 1 && card.prompt === prompts.first, "\(mode): the card hosts the same prompt the popover shows")
        expect(card.fittingSize == card.prompt.fittingSize, "\(mode): the card is the prompt's size, 236 pt wide")
        expect(card.prompt.question == "Allow 127.0.0.1:47127 to show notifications?", "\(mode): the card asks with the host too")
        let glass = card.subviews.compactMap { $0 as? NSVisualEffectView }.first
        expect(glass?.material == .popover && glass?.state == .active, "\(mode): the card is the popover's glass, not a navy fill")
        expect(card.layer?.backgroundColor == nil, "\(mode): no colour of its own under the glass")
    }

    @MainActor
    private static func checkKeys() {
        var pressed: [Int] = []
        let view = prompt("https://meet.google.com/", 1) { pressed.append($0) }
        let window = NSPanel(contentRect: NSRect(x: -10000, y: -10000, width: 300, height: 200), styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = view
        expect(view.acceptsFirstResponder, "the prompt can take the keys")
        for (code, chars) in [(UInt16(36), "\r"), (76, "\u{3}"), (53, "\u{1b}")] {
            view.keyDown(with: key(code, chars, window: window))
        }
        expect(pressed == [0, 0, 1], "Return and Enter press Allow, Esc presses Not Now: \(pressed)")
        view.cancelOperation(nil)
        expect(pressed == [0, 0, 1, 1], "a cancel (⌘.) is Not Now")
        window.close()
    }

    private static func key(_ code: UInt16, _ chars: String, window: NSWindow) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                         context: nil, characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code)!
    }

    private static func textFields(in view: NSView) -> [NSTextField] {
        view.subviews.flatMap { v -> [NSTextField] in ((v as? NSTextField).map { [$0] } ?? []) + textFields(in: v) }
    }

    private static func isBold(_ text: NSAttributedString, at index: Int) -> Bool {
        guard let font = text.attribute(.font, at: index, effectiveRange: nil) as? NSFont else { return false }
        return font.fontDescriptor.symbolicTraits.contains(.bold)
    }

    @MainActor
    private static func draw(_ view: NSView) -> NSBitmapImageRep {
        view.frame = NSRect(origin: .zero, size: view.fittingSize)
        view.layoutSubtreeIfNeeded()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        NSApp.effectiveAppearance.performAsCurrentDrawingAppearance { view.cacheDisplay(in: view.bounds, to: rep) }
        return rep
    }

    /// sRGB 0…255 components and alpha at a point in the view's (flipped) coordinates.
    @MainActor
    private static func pixel(_ rep: NSBitmapImageRep, at p: NSPoint, in view: NSView) -> (Int, Int, Int, Int) {
        let scale = CGFloat(rep.pixelsWide) / view.bounds.width
        let y = view.isFlipped ? p.y : view.bounds.height - p.y
        guard let c = rep.colorAt(x: Int(p.x * scale), y: Int(y * scale))?.usingColorSpace(.sRGB) else { return (0, 0, 0, 0) }
        func v(_ x: CGFloat) -> Int { Int((x * 255).rounded()) }
        return (v(c.redComponent), v(c.greenComponent), v(c.blueComponent), v(c.alphaComponent))
    }

    private static func close(_ a: (Int, Int, Int, Int), _ b: (Int, Int, Int, Int)) -> Bool {
        abs(a.0 - b.0) <= 6 && abs(a.1 - b.1) <= 6 && abs(a.2 - b.2) <= 6 && abs(a.3 - b.3) <= 6
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        checks += 1
        guard condition() else {
            FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
            exit(1)
        }
    }
}
