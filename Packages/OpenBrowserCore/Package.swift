// swift-tools-version:5.10
import PackageDescription

// OpenBrowser's decisions that need no window and no Chromium: models, Arc import mapping, layout
// arithmetic. A package of its own so `swift test --package-path Packages/OpenBrowserCore` builds
// and runs without vendor/engine (a target in the root package would need the engine first).
let package = Package(
    name: "OpenBrowserCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "OpenBrowserCore", targets: ["OpenBrowserCore"]),
    ],
    targets: [
        .target(name: "OpenBrowserCore"),
        .testTarget(name: "OpenBrowserCoreTests", dependencies: ["OpenBrowserCore"], resources: [.copy("Fixtures")]),
    ],
    swiftLanguageVersions: [.v5]
)
