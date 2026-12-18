// Build picker thumbnails and unmasked iOS alternatives from the supplied marks.
// Run from the repository root with swift scripts/make-app-icons.swift.
import AppKit

let resources = "iOS/OpenBrowser/Resources/Assets.xcassets"
let output = "resources/app-icons"
let source = "brand/beyond/png"
let files = FileManager.default

struct Theme {
    let id: String
    let ink: String
    let colours: [Int]
    var name: String {
        id == "segments" ? "AppIcon" : "AppIcon-" + id.split(separator: "-").map { $0.capitalized }.joined()
    }
}

let themes: [Theme] = [
    Theme(id: "segments", ink: "lime", colours: [0x191B22]),
    Theme(id: "original", ink: "graphite", colours: [0xC5FF80]),
    Theme(id: "mono", ink: "black", colours: [0xF5F5F5]),
    Theme(id: "midnight", ink: "lime", colours: [0x090A10]),
    Theme(id: "violet", ink: "lime", colours: [0x6940AC]),
    Theme(id: "candy", ink: "graphite", colours: [0xFFA1D2, 0xFFD3AE]),
    Theme(id: "hologram", ink: "graphite", colours: [0xB4BCFF, 0xB0FFE4, 0xFFD7F8]),
    Theme(id: "neon", ink: "lime", colours: [0x4521B3, 0x111526]),
    Theme(id: "fluted-glass", ink: "graphite", colours: [0xD4DCE5, 0xFFFFFF, 0xAAB6CC]),
    Theme(id: "schoolbook", ink: "white", colours: [0x2565A9, 0x182D62]),
    Theme(id: "colorful", ink: "graphite", colours: [0xFF9898, 0xFFDA80, 0xC5FF80]),
    Theme(id: "canary", ink: "graphite", colours: [0xFFE048, 0xFFAD28]),
    Theme(id: "early-birds", ink: "white", colours: [0xE0462D, 0x893476])
]

func render(_ theme: Theme, pixels: Int, mac: Bool, file: String) throws {
    let size = CGFloat(pixels)
    let bounds = CGRect(x: 0, y: 0, width: size, height: size)
    let alpha: CGImageAlphaInfo = mac ? .premultipliedLast : .noneSkipLast
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                            bytesPerRow: pixels * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: alpha.rawValue)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    NSGraphicsContext.current?.imageInterpolation = .high
    let tile = mac ? bounds.insetBy(dx: size / 24, dy: size / 24) : bounds
    if mac {
        let corner = size * 26 / 120
        NSBezierPath(roundedRect: tile, xRadius: corner, yRadius: corner).addClip()
    }
    let colours = theme.colours.map { rgb in
        NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
    if colours.count == 1 {
        colours[0].setFill()
        tile.fill()
    } else {
        NSGradient(colors: colours)!.draw(in: tile, angle: -62)
    }
    let mark = NSImage(contentsOfFile: "\(source)/mark-\(theme.ink)/openbrowser-1024.png")!
    let ratio: CGFloat = theme.id == "violet" ? 0.72 : 0.82
    let inset = tile.width * (1 - ratio * 120 / 110) / 2
    mark.draw(in: tile.insetBy(dx: inset, dy: inset))
    try NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
}

for theme in themes {
    let preview = "\(resources)/\(theme.name)-Preview.imageset"
    try render(theme, pixels: 512, mac: false, file: preview + "/icon.png")
    let ios = "\(resources)/\(theme.name).appiconset"
    if files.fileExists(atPath: ios) {
        try render(theme, pixels: 1024, mac: false, file: ios + "/AppIcon.png")
    }
    let path = "\(output)/\(theme.id).png"
    let supplied = ["segments": "dark", "original": "lime", "mono": "light"]
    if let name = supplied[theme.id] {
        try Data(contentsOf: URL(fileURLWithPath: "\(source)/app-icon-\(name)/openbrowser-512.png"))
            .write(to: URL(fileURLWithPath: path))
    } else {
        try render(theme, pixels: 512, mac: true, file: path)
    }
}
