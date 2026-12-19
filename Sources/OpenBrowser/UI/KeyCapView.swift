import AppKit

/// One key cap (KeyCapSpec, UI audit C4): a flat face in a wash of the ink of what it sits on, the key's name on it.
/// `.field` goes after a search field's hint, as in ⌘T's bar and Home's search field. A toast and the agent pill draw the
/// same `.large` cap in their own layers.
final class KeyCapView: NSView {
    let spec: KeyCapSpec
    /// The key: "Tab", "⌘S", "↩". ⇥ is spelled out.
    var key = "" {
        didSet {
            label.stringValue = KeyCapSpec.title(key)
            needsLayout = true
        }
    }
    /// The text colour of what the cap sits on. The face and the name are this colour at the spec's alphas.
    var ink: NSColor = .labelColor { didSet { restyle() } }
    private let label: NSTextField

    init(_ spec: KeyCapSpec) {
        self.spec = spec
        label = NSTextField.sidebarLabel(size: spec.textSize, weight: .semibold)
        label.alignment = .center
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = spec.radius
        layer?.cornerCurve = .continuous
        addSubview(label)
        restyle()
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Its width for its key: the name and the spec's padding, never narrower than tall.
    var fittingWidth: CGFloat { spec.width(text: label.attributedStringValue.size().width) }

    override func layout() {
        super.layout()
        let h = label.intrinsicContentSize.height
        label.frame = NSRect(x: -SidebarText.inset, y: (bounds.height - h) / 2, width: bounds.width + 2 * SidebarText.inset, height: h)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        restyle()
    }

    private func restyle() {
        // A dynamic ink (labelColor) resolves for the cap's own appearance, not whatever drew last.
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = ink.withAlphaComponent(spec.fill).cgColor
        }
        label.textColor = ink.withAlphaComponent(spec.glyph)
    }

    /// For scenarios: every key cap on screen in OpenBrowser's windows, "<key> <width>x<height> r<radius>" each.
    static func debugOnScreen() -> String {
        func caps(_ v: NSView) -> [KeyCapView] { (v as? KeyCapView).map { [$0] } ?? v.subviews.flatMap(caps) }
        let all = NSApp.windows.filter(\.isVisible).compactMap { $0.contentView?.superview ?? $0.contentView }.flatMap(caps)
        let shown = all.filter { !$0.isHiddenOrHasHiddenAncestor }.map(\.readout)
        return shown.isEmpty ? "none" : shown.joined(separator: "|")
    }

    /// For scenarios: "<key> <width>x<height> r<radius>".
    var readout: String {
        "\(label.stringValue) \(Int(frame.width.rounded()))x\(Int(frame.height.rounded())) r\(layer?.cornerRadius ?? 0)"
    }
}
