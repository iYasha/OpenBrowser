import AppKit

/// Keep page-supplied text in its own label so its writing direction cannot reorder the domain.
@MainActor
final class AddressTitleLabel {
    let view = NSTextField.sidebarLabel(size: 13)
    private let fadeMask = CAGradientLayer()

    init() {
        view.lineBreakMode = .byClipping
        view.baseWritingDirection = .leftToRight
        view.alignment = .left
        view.isHidden = true
    }

    func show(_ text: String, color: NSColor?) {
        view.stringValue = text
        view.textColor = color
        view.alphaValue = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast ? 0.85 : 0.62
        if text.isEmpty { view.isHidden = true }
    }

    var shownText: String { view.isHidden ? "" : view.stringValue }

    /// The toolbar decides which buttons fit before offering the title any space.
    func width(fitting room: CGFloat) -> CGFloat {
        let width = ceil(view.attributedStringValue.size().width)
        return AddressPageTitle.fitsTitle(width: width, remaining: room) ? min(width, room) : 0
    }

    /// Both bars fade long titles. The sidebar also fades long domains, while a split pane
    /// keeps the toolbar's normal truncation for the address itself.
    @discardableResult
    func layout(after address: NSTextField, room: CGFloat, fadeAddress: Bool = false) -> ClosedRange<Double>? {
        let addressWidth = ceil(address.attributedStringValue.size().width)
        let titleWidth = view.attributedStringValue.size().width
        let remaining = room - addressWidth
        view.isHidden = address.isHidden || !AddressPageTitle.fitsTitle(width: titleWidth, remaining: remaining)
        if !view.isHidden {
            view.frame = NSRect(x: address.frame.minX + addressWidth, y: address.frame.minY,
                                width: remaining + 2 * SidebarText.inset, height: address.frame.height)
        }
        let target = view.isHidden ? address : view
        let drawn = view.isHidden ? addressWidth : addressWidth + titleWidth
        let other = view.isHidden ? view : address
        if other.layer?.mask === fadeMask { other.layer?.mask = nil }
        guard (!view.isHidden || fadeAddress), target.bounds.width > 0,
              let fade = SidebarAddressField.fade(textWidth: drawn, room: room) else {
            if target.layer?.mask === fadeMask { target.layer?.mask = nil }
            return nil
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fadeMask.frame = target.bounds
        fadeMask.startPoint = CGPoint(x: 0, y: 0.5)
        fadeMask.endPoint = CGPoint(x: 1, y: 0.5)
        let w = target.bounds.width, inset = SidebarText.inset - (target.frame.minX - address.frame.minX)
        fadeMask.colors = [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor, NSColor.clear.cgColor]
        fadeMask.locations = [0, NSNumber(value: (inset + fade.lowerBound) / w),
                              NSNumber(value: (inset + fade.upperBound) / w), 1]
        target.layer?.mask = fadeMask
        CATransaction.commit()
        return fade
    }
}
