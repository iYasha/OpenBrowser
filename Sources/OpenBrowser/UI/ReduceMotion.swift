import AppKit

/// System Settings ▸ Accessibility ▸ Display ▸ Reduce motion, read where an animation decides whether to move.
/// openbrowser://debug?reduceMotion=on|off stands in for the switch in a scenario (system goes back to macOS's): GitHub's
/// virtual Mac has it on, where the agent glow's step and the sidebar marks' pulse stood still and their scenarios
/// read nothing (8 Dec 2026).
enum ReduceMotion {
    /// Written on the main thread only, by the debug URL.
    /// What the scenario set, nil for macOS's. SwiftUI's accessibilityReduceMotion doesn't see it, so a view that
    /// reads that one takes this first (MemberCardView).
    nonisolated(unsafe) private(set) static var forced: Bool? = testOff ? false : nil

    /// OPENBROWSER_TEST_REDUCE=off: a test copy takes Reduce motion and Reduce transparency as off, whatever the Mac says.
    /// GitHub's virtual Mac has both on, and the scenarios read what a Mac with them off shows (.github/workflows/nightly.yml).
    static let testOff = ProcessInfo.processInfo.environment["OPENBROWSER_TEST_REDUCE"] == "off"

    static var isOn: Bool { forced ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// The form a motion of `kind` takes now: as designed, or its calm form with the switch on (OpenBrowserCore Motion).
    static func calm(_ kind: Motion.Kind) -> Motion.Calm { Motion.calm(kind, reduceMotion: isOn) }

    @MainActor static func force(_ on: Bool?) { forced = on }
}

extension CALayer {
    /// What the animations under way on this layer and those in it move, for tests: "transform.scale", "path", … A fade, a
    /// colour or new contents move nothing, so with Reduce Motion on this is empty.
    var movingKeyPaths: [String] {
        func paths(_ a: CAAnimation) -> [String] {
            (a as? CAAnimationGroup)?.animations?.flatMap(paths) ?? (a as? CAPropertyAnimation)?.keyPath.map { [$0] } ?? []
        }
        let own = (animationKeys() ?? []).compactMap { animation(forKey: $0) }.flatMap(paths).filter { path in
            ["transform", "sublayerTransform", "position", "bounds", "path", "shadowPath"].contains { path.hasPrefix($0) }
        }
        return own + (sublayers ?? []).flatMap(\.movingKeyPaths)
    }
}
