// Renders the DMG window background, resources/dmg/background.png: an 800x400 pt
// canvas at 2x (1600x800 px, 144 dpi) with the brand colours glowing in from the
// corners, the install line, and a chevron between the two icons.
// Layout must match resources/dmg/settings.py (icons centred at x 190 and 610).
//   swift scripts/make-dmg-background.swift
import Cocoa

let W: CGFloat = 800, H: CGFloat = 400, scale: CGFloat = 2

extension NSColor {
    convenience init(hex: String, alpha: CGFloat = 1) {
        let v = Int(hex.dropFirst(), radix: 16)!
        self.init(srgbRed: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255,
                  blue: CGFloat(v & 0xff) / 255, alpha: alpha)
    }
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * scale), pixelsHigh: Int(H * scale),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: W, height: H)  // points, so the PNG is written at 144 dpi
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let cg = NSGraphicsContext.current!.cgContext

// Use the Beyond palette from brand/beyond/palette.json.
NSColor(hex: "#F5F5F5").setFill()
NSRect(x: 0, y: 0, width: W, height: H).fill()

func glow(_ hex: String, at p: NSPoint, radius: CGFloat, alpha: CGFloat, squash: CGFloat = 1) {
    let c = NSColor(hex: hex)
    let g = NSGradient(colorsAndLocations: (c.withAlphaComponent(alpha), 0),
                       (c.withAlphaComponent(alpha * 0.45), 0.45),
                       (c.withAlphaComponent(0), 1))!
    cg.saveGState()
    cg.translateBy(x: p.x, y: p.y)
    cg.scaleBy(x: 1, y: squash)
    g.draw(fromCenter: .zero, radius: 0, toCenter: .zero, radius: radius, options: [])
    cg.restoreGState()
}
glow("#C5FF80", at: NSPoint(x: -20, y: -35), radius: 420, alpha: 0.56, squash: 0.75)
glow("#C5FF80", at: NSPoint(x: W + 20, y: H + 40), radius: 350, alpha: 0.34, squash: 0.8)

// Install line: "To install, drag OpenBrowser to Applications", names in bold.
let size: CGFloat = 17
let grey = NSColor(hex: "#191B22", alpha: 0.6), ink = NSColor(hex: "#191B22")
let regular = NSFont.systemFont(ofSize: size, weight: .regular)
let bold = NSFont.systemFont(ofSize: size, weight: .semibold)
let line = NSMutableAttributedString()
for (text, strong) in [("To install, drag ", false), ("OpenBrowser", true), (" to ", false), ("Applications", true)] {
    line.append(NSAttributedString(string: text, attributes: [
        .font: strong ? bold : regular, .foregroundColor: strong ? ink : grey, .kern: -0.1,
    ]))
}
let textSize = line.size()
line.draw(at: NSPoint(x: (W - textSize.width) / 2, y: H - 53 - textSize.height / 2))

// Chevrons: three, fading in toward Applications, centred between the icons.
let chevronY = H - 193, step: CGFloat = 16.5, half: CGFloat = 10
for (i, alpha) in [0.22, 0.5, 1.0].enumerated() {
    let x = W / 2 - step + CGFloat(i) * step
    let p = NSBezierPath()
    p.move(to: NSPoint(x: x - 4.5, y: chevronY + half))
    p.line(to: NSPoint(x: x + 4.5, y: chevronY))
    p.line(to: NSPoint(x: x - 4.5, y: chevronY - half))
    p.lineWidth = 3.4
    p.lineCapStyle = .round
    p.lineJoinStyle = .round
    ink.withAlphaComponent(alpha).setStroke()
    p.stroke()
}

NSGraphicsContext.restoreGraphicsState()
let out = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "resources/dmg/background.png")
try FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
try rep.representation(using: .png, properties: [:])!.write(to: out)
print("Wrote \(out.path)")
