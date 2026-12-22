import AppKit

/// The menu bar item of Settings ▸ Advanced ▸ "Keep OpenBrowser in the menu bar" (GitHub #231). Arc has
/// none, so it is a plain macOS status item: the Beyond mark as a template image, and a menu that
/// AppDelegate builds each time it opens (the shortcuts follow Settings ▸ Shortcuts).
@MainActor
final class MenuBarItem: NSObject, NSMenuDelegate {
    private let item: NSStatusItem
    private let build: (NSMenu) -> Void

    init(build: @escaping (NSMenu) -> Void) {
        self.build = build
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        item.button?.image = Self.icon
        item.button?.setAccessibilityLabel(L10n.tr("OpenBrowser"))
        item.button?.toolTip = L10n.tr("OpenBrowser")  // keeps AppKit's tooltip: the menu bar's, outside any window
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
    }

    func remove() { NSStatusBar.system.removeStatusItem(item) }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        build(menu)
    }

    static let icon: NSImage = {
        let image = Bundle.main.url(forResource: "openbrowser-mark-mono", withExtension: "png", subdirectory: "brand")
            .flatMap { NSImage(contentsOf: $0) } ?? NSImage()
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }()
}
