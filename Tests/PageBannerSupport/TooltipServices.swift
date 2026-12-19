import AppKit

/// ArcTooltip's `arcHelp` as far as the banners use it (their buttons' tips), its words kept for the test to read.
/// The real one (Sources/OpenBrowser/UI/ArcTooltip.swift) needs OpenBrowserCEF, which this harness doesn't link.
private var helps: [ObjectIdentifier: String] = [:]

extension NSView {
    var arcHelp: String? {
        get { helps[ObjectIdentifier(self)] }
        set { helps[ObjectIdentifier(self)] = newValue }
    }
}
