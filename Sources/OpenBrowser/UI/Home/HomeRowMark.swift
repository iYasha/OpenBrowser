import AppKit

/// Template for the new tab row. Use the same artwork as the menu bar.
enum HomeRowMark {
    static let image: NSImage = {
        let image = Bundle.main.url(forResource: "openbrowser-mark-mono", withExtension: "png", subdirectory: "brand")
            .flatMap { NSImage(contentsOf: $0) } ?? NSImage()
        image.size = NSSize(width: 32, height: 32)
        image.isTemplate = true
        image.accessibilityDescription = L10n.tr("New Tab")
        return image
    }()
}
