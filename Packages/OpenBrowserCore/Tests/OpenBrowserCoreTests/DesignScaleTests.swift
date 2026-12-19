import CoreGraphics
import OpenBrowserCore
import Foundation
import Testing

/// One short scale for corners, type and timing (UI audit F1, Dec 2026), and the surfaces that already draw from it.
struct DesignScaleTests {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    @Test func radii() {
        #expect(DesignScale.Radius.steps == [4, 6, 8, 10, 12, 16])
        #expect(DesignScale.Radius.pill(height: 28) == 14)
    }

    @Test func typeSizes() {
        #expect(DesignScale.Text.steps == [10, 11, 12, 13, 14, 15, 18, 22, 28])
        #expect(DesignScale.Text.body == 13, "macOS's body size")
    }

    @Test func motion() {
        #expect(DesignScale.Motion.steps == [0.12, 0.2, 0.35])
        // The spring in Core Animation's terms settles as SwiftUI's response/damping one does: (2π/0.35)² and 4π·0.8/0.35.
        #expect(abs(DesignScale.Motion.springStiffness - 322.27) < 0.1)
        #expect(abs(DesignScale.Motion.springDampingCoefficient - 28.72) < 0.1)
    }

    /// An old value goes to the nearest step, the smaller on a tie; none of the first stage's moved more than 2 pt.
    @Test func nearest() {
        #expect(DesignScale.nearest(5.5, in: DesignScale.Radius.steps) == 6)
        #expect(DesignScale.nearest(7, in: DesignScale.Radius.steps) == 6)
        #expect(DesignScale.nearest(15, in: DesignScale.Radius.steps) == 16)
        #expect(DesignScale.nearest(17, in: DesignScale.Text.steps) == 18)
        #expect(DesignScale.nearest(26, in: DesignScale.Text.steps) == 28)
        #expect(DesignScale.nearest(0.28, in: DesignScale.Motion.steps) == 0.35)
        #expect(DesignScale.isOnScale(13, in: DesignScale.Text.steps))
        #expect(!DesignScale.isOnScale(11.5, in: DesignScale.Text.steps))
    }

    /// The surfaces moved to the scale so far (Reader, the home page, the Settings window's kit) name every corner
    /// radius, type size and animation duration: from DesignScale, or a named measurement of Arc's (SettingsMetrics).
    /// A bare number there is a value that skipped the scale. The ones kept on purpose are listed with why.
    @Test func firstStageSurfacesNameTheirValues() throws {
        let files = [
            "Sources/OpenBrowser/UI/Reader/ReaderOverlayView.swift",
            "Sources/OpenBrowser/UI/Home/HomeKit.swift",
            "Sources/OpenBrowser/UI/Home/HomeExtrasViews.swift",
            "Sources/OpenBrowser/UI/Home/RiseHomeView.swift",
            "Sources/OpenBrowser/UI/Settings/SettingsKit.swift",
            "Sources/OpenBrowser/UI/Settings/SettingsWindowController.swift",
        ]
        let kept: Set<String> = [
            "RiseHomeView.swift 0.05",  // a press lands at once, under the scale's fastest
            "SettingsKit.swift 0.6",    // a Settings search's lit row lingers as it fades
        ]
        // What follows one of these is a corner radius, a type size or a duration (a pill's height is not).
        let key = try NSRegularExpression(pattern:
            #"(?:cornerRadius\s*[:=]|ofSize:|\.system\(size:|setFont\(size:|letterSize\s*=|textSize \?\?|titleSize:|duration\s*[:=])\s*([^,)\n]*)"#)
        let number = try NSRegularExpression(pattern: #"(?<![\w.])\d+(?:\.\d+)?(?![\w.])"#)
        var bare: [String] = []
        for path in files {
            let name = (path as NSString).lastPathComponent
            let lines = try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8).components(separatedBy: "\n")
            for (i, line) in lines.enumerated() where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                let ns = line as NSString
                for m in key.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
                    let value = ns.substring(with: m.range(at: 1))
                        .replacingOccurrences(of: #"pill\(height:.*"#, with: "", options: .regularExpression) as NSString
                    for n in number.matches(in: value as String, range: NSRange(location: 0, length: value.length)) {
                        let literal = value.substring(with: n.range)
                        if !kept.contains("\(name) \(literal)") { bare.append("\(name):\(i + 1) \(literal)") }
                    }
                }
            }
        }
        #expect(bare.isEmpty, "\(bare.joined(separator: "\n"))")
    }
}
