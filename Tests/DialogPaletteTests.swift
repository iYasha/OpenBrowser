import AppKit
import SwiftUI

/// The sheets drawn outside AppDialog (Create a new Profile and its spaces step, Change Profile, Edit Pinned URL) look
/// like AppDialog's in both appearances: Arc's light card (#FAFBFF) in Light mode and its dark one (#161C2F) in Dark, the
/// one 37 pt text field AppDialog asks for a name in, the one accent (`DialogPalette.accentFill`, #3239FB) for the default
/// button, the space tile and the profile pill, and DialogSurface's one corner radius. They drew Arc's dark card and white
/// titles in Light mode too, a 49 pt or 5.5 pt field of their own, and four other blues (#3B3C8F, #2E36E7, #4049DC).
@main
enum DialogPaletteTests {
    private static var checks = 0

    @MainActor
    static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        expect(DialogSurface().cornerRadius == 16, "every dialog card has AppDialog's 16 pt corners, not 24")
        let parent = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 900, height: 700),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false
        parent.orderBack(nil)
        for dark in [false, true] {
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let palette = DialogPalette(dark: dark)
            let mode = dark ? "Dark" : "Light"
            checkEditPinnedURL(over: parent, palette, mode)
            checkNewProfile(over: parent, palette, mode)
            checkChangeProfile(over: parent, palette, mode)
            checkSpacesStep(over: parent, palette, mode)
            checkAppDialogField(over: parent, palette, mode)
        }
        parent.close()
        print("dialog palette: \(checks) checks passed")
    }

    // MARK: The dialogs

    @MainActor
    private static func checkEditPinnedURL(over parent: NSWindow, _ palette: DialogPalette, _ mode: String) {
        var saved: String?
        var close: (() -> Void)?
        DialogPanel.present(over: parent) { done in
            close = done
            return EditPinnedURLDialog(url: "https://example.com/", onSave: { saved = $0 }, onCancel: done)
        }
        let window = sheet(over: parent)
        let image = bitmap(of: window)
        checkCard(image, palette, "Edit Pinned URL (\(mode))")
        expect(count(image, palette.title) > 40, "Edit Pinned URL's title is the palette's title ink in \(mode) mode")
        guard let field = checkField(in: window, palette, "Edit Pinned URL (\(mode))") else { return }
        expect(field.field.stringValue == "https://example.com/", "Edit Pinned URL's field holds the pinned URL")
        expect(count(image, palette.fieldFill, in: field) > 100, "Edit Pinned URL's field is filled with the palette's field fill in \(mode) mode")
        submit(field)
        expect(saved == "https://example.com/", "Return in Edit Pinned URL's field saves the URL, as before")
        close?()
    }

    @MainActor
    private static func checkNewProfile(over parent: NSWindow, _ palette: DialogPalette, _ mode: String) {
        var created: String?
        var close: (() -> Void)?
        DialogPanel.present(over: parent) { done in
            close = done
            return NewProfileDialog(spaces: [], ticked: [], onCreate: { name, _ in created = name }, onCancel: done)
        }
        let window = sheet(over: parent)
        checkCard(bitmap(of: window), palette, "Create a new Profile (\(mode))")
        guard let field = checkField(in: window, palette, "Create a new Profile (\(mode))") else { return }
        type("Work", into: field)
        let image = bitmap(of: window)
        // Next, with a name: the accent, as Create Profile on the next step and every AppDialog's default button.
        expect(count(image, palette.accentFill) > 400, "Create a new Profile's Next is the dialog accent #3239FB in \(mode) mode")
        let navy = count(image, hex(0x3B3C8F))
        expect(navy < 100, "Create a new Profile's Next isn't the dim navy #3B3C8F in \(mode) mode (\(navy) pixels)")
        submit(field)
        expect(created == "Work", "Return in the name field goes on (with no spaces, creates the profile)")
        close?()
    }

    @MainActor
    private static func checkChangeProfile(over parent: NSWindow, _ palette: DialogPalette, _ mode: String) {
        var close: (() -> Void)?
        DialogPanel.present(over: parent) { done in
            close = done
            return ChangeProfileDialog(space: space("Work"), profiles: [], spaces: [], onChange: { _ in }, onCreate: { _, _ in }, onCancel: done)
        }
        let window = sheet(over: parent)
        let image = bitmap(of: window)
        checkCard(image, palette, "Change Profile (\(mode))")
        expect(count(image, palette.title) > 40, "Change Profile's title is the palette's title ink in \(mode) mode")
        // The tile behind the space's icon, the profile pill and Change Profile: one blue.
        expect(count(image, palette.accentFill) > 4000, "Change Profile's tile, pill and button are the dialog accent in \(mode) mode")
        let pill = count(image, hex(0x2E36E7)), tile = count(image, hex(0x4049DC))
        expect(pill < 100 && tile < 100, "Change Profile has no blue of its own (#2E36E7 pill: \(pill), #4049DC tile: \(tile)) in \(mode) mode")
        close?()
    }

    @MainActor
    private static func checkSpacesStep(over parent: NSWindow, _ palette: DialogPalette, _ mode: String) {
        var close: (() -> Void)?
        DialogPanel.present(over: parent) { done in
            close = done
            return ProfileSpacesStep(spaces: [space("Work"), space("Home")], ticked: .constant([]), onBack: done, onCreate: {})
        }
        let window = sheet(over: parent)
        let image = bitmap(of: window)
        checkCard(image, palette, "Which Spaces should use this Profile? (\(mode))")
        expect(count(image, palette.title) > 40, "the spaces step's title is the palette's title ink in \(mode) mode")
        expect(count(image, palette.accentFill) > 400, "Create Profile is the dialog accent in \(mode) mode")
        close?()
    }

    /// AppDialog asks for a name in the same field.
    @MainActor
    private static func checkAppDialogField(over parent: NSWindow, _ palette: DialogPalette, _ mode: String) {
        let rename = AppDialog(title: "Rename your Profile", actions: [DialogAction("Save"), .cancel], input: "Work", placeholder: "Profile name",
                               requiresInput: true, icon: .none)
        rename.present(over: parent) { _ in }
        let window = sheet(over: parent)
        checkCard(bitmap(of: window), palette, "Rename your Profile (\(mode))")
        _ = checkField(in: window, palette, "Rename your Profile (\(mode))")
        rename.close()
    }

    // MARK: What each checks

    /// The card's colour, a little in from its top right corner (clear of the title and the sheet's edge), and no
    /// pixel of the other appearance's card.
    @MainActor
    private static func checkCard(_ image: NSBitmapImageRep, _ palette: DialogPalette, _ name: String) {
        let c = image.colorAt(x: image.pixelsWide - 40, y: 40)!
        expect(near(c, palette.card), "\(name): the card is \(hexString(palette.card)), not \(c)")
        // A few pixels of text edges can land near the other card's colour; its card would be tens of thousands.
        let other = DialogPalette(dark: !palette.isDark).card, stray = count(image, other)
        expect(stray < 100, "\(name): nothing of the \(palette.isDark ? "light" : "dark") card \(hexString(other)) shows (\(stray) pixels)")
    }

    /// The one text field: 37 pt tall, the palette's ink, its placeholder at 45 % of it.
    @MainActor
    @discardableResult
    private static func checkField(in window: NSWindow, _ palette: DialogPalette, _ name: String) -> DialogInputContainer? {
        guard let container = find(DialogInputContainer.self, in: window.contentView) else {
            expect(false, "\(name): asks in the dialogs' one text field (DialogInputContainer), not a field of its own")
            return nil
        }
        expect(container.frame.height == 37, "\(name): the field is 37 pt tall, not \(container.frame.height)")
        let ink = container.field.textColor?.usingColorSpace(.sRGB)
        expect(ink.map { near($0, palette.fieldText) } == true, "\(name): the field's text is the palette's field ink")
        let prompt = container.field.placeholderAttributedString
        let promptInk = prompt.flatMap { $0.length > 0 ? $0.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor : nil }?
            .usingColorSpace(.sRGB)
        expect(promptInk.map { abs($0.alphaComponent - 0.45) < 0.01 && near($0.withAlphaComponent(1), palette.fieldText) } == true,
               "\(name): the placeholder is the field ink at 45 %")
        return container
    }

    // MARK: Helpers

    private static func space(_ title: String) -> Space {
        Space(id: UUID(), title: title, emoji: "💼", theme: SpaceTheme.presets[0], favoritesContainerID: UUID(), pinnedContainerID: UUID(),
              todayContainerID: UUID(), createdAt: Date())
    }

    @MainActor
    private static func type(_ text: String, into container: DialogInputContainer) {
        container.window?.makeFirstResponder(container.field)
        container.field.currentEditor()?.insertText(text)
        NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: container.field)
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }

    /// Return in the field, as its editor sends it.
    @MainActor
    private static func submit(_ container: DialogInputContainer) {
        container.window?.makeFirstResponder(container.field)
        (container.field.currentEditor() as? NSTextView)?.doCommand(by: #selector(NSResponder.insertNewline(_:)))
    }

    @MainActor
    private static func sheet(over parent: NSWindow) -> DialogPanel {
        guard let window = parent.attachedSheet as? DialogPanel else { fatalError("Dialog sheet missing") }
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        return window
    }

    @MainActor
    private static func bitmap(of window: NSWindow) -> NSBitmapImageRep {
        guard let view = window.contentView else { fatalError("Dialog content missing") }
        window.colorSpace = .sRGB
        view.layoutSubtreeIfNeeded()
        guard let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * 2), pixelsHigh: Int(view.bounds.height * 2),
                                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                           bytesPerRow: 0, bitsPerPixel: 0) else { fatalError("Dialog bitmap missing") }
        image.size = view.bounds.size
        view.cacheDisplay(in: view.bounds, to: image)
        return image
    }

    private static func hex(_ value: UInt32) -> RGB {
        RGB(Double(value >> 16 & 0xFF) / 255, Double(value >> 8 & 0xFF) / 255, Double(value & 0xFF) / 255)
    }

    private static func hexString(_ c: RGB) -> String {
        String(format: "#%02X%02X%02X", Int((c.r * 255).rounded()), Int((c.g * 255).rounded()), Int((c.b * 255).rounded()))
    }

    private static func near(_ c: NSColor, _ rgb: RGB) -> Bool {
        abs(c.redComponent - rgb.r) * 255 < 3 && abs(c.greenComponent - rgb.g) * 255 < 3 && abs(c.blueComponent - rgb.b) * 255 < 3
    }

    /// Pixels of `rgb`, in the whole image or inside `view`'s frame.
    @MainActor
    private static func count(_ image: NSBitmapImageRep, _ rgb: RGB, in view: NSView? = nil) -> Int {
        var xs = 0..<image.pixelsWide, ys = 0..<image.pixelsHigh
        if let view, let content = view.window?.contentView {
            let r = view.convert(view.bounds, to: content)
            let top = content.isFlipped ? r.minY : content.bounds.height - r.maxY
            xs = max(0, Int(r.minX * 2))..<min(image.pixelsWide, Int(r.maxX * 2))
            ys = max(0, Int(top * 2))..<min(image.pixelsHigh, Int((top + r.height) * 2))
        }
        var n = 0
        for y in ys { for x in xs { if let c = image.colorAt(x: x, y: y), near(c, rgb) { n += 1 } } }
        return n
    }

    @MainActor
    private static func find<T: NSView>(_ type: T.Type, in view: NSView?) -> T? {
        guard let view else { return nil }
        if let found = view as? T { return found }
        for subview in view.subviews { if let found = find(type, in: subview) { return found } }
        return nil
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else { fatalError(message) }
        checks += 1
    }
}

/// What the profile dialogs reach outside the sheet: the space menu's items and the log.
enum MenuItems {
    @discardableResult
    static func add(_ menu: NSMenu, _ title: String, enabled: Bool = true, on: Bool? = nil, image: NSImage? = nil,
                    _ run: @escaping () -> Void) -> NSMenuItem {
        menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
    }
}

enum OpenBrowserLog {
    static func note(_ message: String) {}
}

/// As SpaceEditorView.swift declares it (that file needs the space editor's whole UI).
enum SpaceProfileChoice: Hashable {
    case existing(UUID?)
    case new
}

// The space's own look, which needs the sidebar (Theme.swift, SpaceMenuIcon.swift, SpaceIconImage.swift): a flat grey
// card, an emoji and no pictures.

/// A space's theme as the spaces step draws it.
struct SpacePalette {
    var isDark = false
}

extension SpaceTheme {
    var palette: SpacePalette { SpacePalette() }
}

struct SpaceBackground: View {
    let palette: SpacePalette
    var body: some View { Color.gray }
}

enum SpaceMenuIcon {
    static func image(for space: Space, size: CGFloat = 13) -> NSImage? { nil }
}

enum SpaceIconImage {
    static func image(_ data: Data, points: CGFloat, template: Bool = false) -> NSImage? { nil }
}

struct SpaceSymbolImage: View {
    let name: String
    let size: CGFloat
    var weight: Font.Weight = .regular
    var body: some View { EmptyView() }
}
