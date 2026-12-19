import AppKit

/// The sidebar's shapes whose corner is one of `SidebarCorners` (the space's name, the header's, dock's and rows' buttons,
/// the URL field's accessories, the player, the drop strip and badge, the empty favorites card, the Library's field):
/// each takes its corner where it is made and again whenever Settings ▸ Design ▸ Sidebar ▸ Tab size ▸ Corners moves, as
/// the rows and tiles do (UI audit A1).
@MainActor
enum SidebarCornerShapes {
    private final class Entry {
        let shape: SidebarCorners.Shape
        let inset: CGFloat
        let side: CGFloat?
        init(shape: SidebarCorners.Shape, inset: CGFloat, side: CGFloat?) {
            self.shape = shape
            self.inset = inset
            self.side = side
        }
    }

    private static let layers = NSMapTable<CALayer, Entry>.weakToStrongObjects()
    /// Views that draw their corner in layout (paths), laid out again when the slider moves.
    private static let views = NSHashTable<NSView>.weakObjects()

    /// The shape's corner under the current setting. `side`: the shape's shorter side, when fixed, so it never rounds
    /// past a capsule. `inset`: for a shape that sits that far inside it, concentric with it (`CornerRoundness.concentric`).
    static func radius(_ shape: SidebarCorners.Shape, side: CGFloat? = nil, inset: CGFloat = 0) -> CGFloat {
        let outer = OpenBrowserMetrics.sidebarCorners.radius(shape, side: side ?? .greatestFiniteMagnitude)
        return inset == 0 ? outer : CornerRoundness.concentric(outer: outer, inset: inset)
    }

    /// Gives `layer` the shape's corner now and whenever the slider moves; `continuous`, on Arc's continuous curve, else
    /// on the circular one the shape had. Calling it again with another shape takes that one instead.
    static func round(_ layer: CALayer?, _ shape: SidebarCorners.Shape, side: CGFloat? = nil, inset: CGFloat = 0, continuous: Bool = true) {
        guard let layer else { return }
        let entry = Entry(shape: shape, inset: inset, side: side)
        layers.setObject(entry, forKey: layer)
        if continuous { layer.cornerCurve = .continuous }
        apply(entry, to: layer)
    }

    /// A rounded rectangle whose corner never passes half its shorter side, nor goes below 0: a dashed line or a fill drawn
    /// on a shape that the slider may round past a capsule.
    static func path(_ rect: CGRect, corner: CGFloat) -> CGPath {
        let r = max(0, min(corner, min(rect.width, rect.height) / 2))
        return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
    }

    /// `view` reads `radius` in its layout (a path, a fill placed there): it lays out again when the slider moves.
    static func relayout(_ view: NSView) {
        views.add(view)
    }

    /// The slider moved: every shape takes its new corner at once, and the views that draw theirs lay out.
    static func densityChanged() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for case let layer as CALayer in layers.keyEnumerator() {
            if let entry = layers.object(forKey: layer) { apply(entry, to: layer) }
        }
        CATransaction.commit()
        for v in views.allObjects { v.needsLayout = true }
    }

    private static func apply(_ entry: Entry, to layer: CALayer) {
        let r = radius(entry.shape, side: entry.side, inset: entry.inset)
        if layer.cornerRadius != r { layer.cornerRadius = r }
        // A button places its hover and press fill with its layer's corner (SidebarGlyphButton, the dock's cells).
        (layer.delegate as? NSView)?.needsLayout = true
    }

    /// Scenarios (openbrowser://debug?sidebarCorners=<label>): for each shape, the corners its layers in `window` have now
    /// ("none" when the window shows none of it), and what the setting asks of it ("header=12/12").
    static func debugLine(in window: NSWindow?) -> String {
        var found: [SidebarCorners.Shape: Set<Int>] = [:]
        for case let layer as CALayer in layers.keyEnumerator() {
            guard let entry = layers.object(forKey: layer), entry.inset == 0,
                  let view = layer.delegate as? NSView, view.window === window, window != nil else { continue }
            found[entry.shape, default: []].insert(Int(layer.cornerRadius.rounded()))
        }
        return SidebarCorners.Shape.allCases.map { shape in
            let drawn = found[shape].map { $0.sorted().map(String.init).joined(separator: ",") } ?? "none"
            return "\(shape.rawValue)=\(drawn)/\(Int(radius(shape)))"
        }.joined(separator: " ")
    }
}
