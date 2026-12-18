import SwiftUI

/// The OpenBrowser "segments" mark from brand/openbrowser-segments.svg, rendered at build time
/// into resources/brand (WebKit, so the multiply blends survive).
struct BrandMark: View {
    var size: CGFloat = 48
    var mono = false

    private static let colour: NSImage? = load("openbrowser-mark@2x")
    /// The colour mark for AppKit views (the home page).
    static var image: NSImage? { colour }
    private static let monoImage: NSImage? = load("openbrowser-mark-mono")

    private static func load(_ name: String) -> NSImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "brand") else { return nil }
        return NSImage(contentsOf: url)
    }

    var body: some View {
        if let img = mono ? BrandMark.monoImage : BrandMark.colour {
            Image(nsImage: img)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .accessibilityLabel("OpenBrowser")
        }
    }
}
