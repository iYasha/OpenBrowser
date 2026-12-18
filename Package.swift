// swift-tools-version:5.10
import PackageDescription
import Foundation

// OpenBrowser builds on Chrome's own framework (docs/chromium-engine.md): OpenBrowserCEF is only the bridge's header, implemented
// inside the framework, which OPENBROWSER_ENGINE_FRAMEWORKS holds (vendor/engine from scripts/fetch-engine.sh by default,
// or the OpenBrowser.app/Contents/Frameworks of a scripts/build-chromium.sh build). Chrome's own helpers come with it.
let engineFrameworks = Context.environment["OPENBROWSER_ENGINE_FRAMEWORKS"] ?? "\(Context.packageDirectory)/vendor/engine"

// Local source builds and the pinned upstream framework expose the same ABI.
let engineName = FileManager.default.fileExists(atPath: engineFrameworks + "/OpenBrowser Framework.framework")
    ? "OpenBrowser Framework" : "Cra Framework"

// Sparkle, the updater framework Arc ships, lives in vendor/sparkle (scripts/fetch-sparkle.sh);
// scripts/build.sh copies Sparkle.framework into OpenBrowser.app/Contents/Frameworks.
let sparkleRoot = "\(Context.packageDirectory)/vendor/sparkle"

let package = Package(
    name: "OpenBrowser",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "OpenBrowser", targets: ["OpenBrowser"]),
        .executable(name: "OpenBrowserPluginHost", targets: ["OpenBrowserPluginHost"]),
        // Loaded by the Dock, not by OpenBrowser; scripts/build.sh wraps it in
        // OpenBrowser.app/Contents/PlugIns/OpenBrowserDockTile.docktileplugin.
        .library(name: "OpenBrowserDockTile", type: .dynamic, targets: ["OpenBrowserDockTile"]),
    ],
    // Models and decisions that need no AppKit or engine, with tests that run without vendor/engine.
    dependencies: [.package(path: "Packages/OpenBrowserCore")],
    targets: [
        .executableTarget(name: "OpenBrowserPluginHost", path: "Sources/OpenBrowserPluginHost",
                          linkerSettings: [.linkedFramework("JavaScriptCore")]),
        // The bridge lives in Chrome's framework (engine/chromium/openbrowser/bridge.mm); this target is its header. The
        // module keeps its name from the CEF days: it is the engine bridge's header, whose names are the bridge's ABI.
        .target(
            name: "OpenBrowserCEF",
            path: "Sources/OpenBrowserCEF",
            exclude: ["OpenBrowserContentBlocker.h"],
            sources: ["ChromiumEngine.m", "ChildWindowAttach.m", "ExceptionDiagnostics.m"],
            publicHeadersPath: "include",
            linkerSettings: [
                // Weak, as Sparkle below: `OpenBrowser --mcp`, the agents' stdio bridge (MCPConnection.bridge), needs neither, and an
                // agent that runs it inside its own sandbox may not map code from OpenBrowser.app; a strong link aborted it in dyld
                // before main (crash-mcp-bridge-sandboxed-launch). The browser itself always finds both in its bundle.
                .unsafeFlags(["-F", engineFrameworks, "-Xlinker", "-weak_framework", "-Xlinker", engineName]),
                .linkedFramework("AppKit"),
            ]
        ),
        // Dock tile plug-in: keeps the icon picked in Settings after OpenBrowser quits.
        .target(
            name: "OpenBrowserDockTile",
            path: "Sources/OpenBrowserDockTile",
            linkerSettings: [.linkedFramework("AppKit")]
        ),
        // The browser itself: AppKit window, SwiftUI sidebar and command bar.
        .executableTarget(
            name: "OpenBrowser",
            dependencies: ["OpenBrowserCEF", .product(name: "OpenBrowserCore", package: "OpenBrowserCore")],
            path: "Sources/OpenBrowser",
            swiftSettings: [.unsafeFlags(["-F", sparkleRoot]), .unsafeFlags(["-Onone"], .when(configuration: .debug))],
            linkerSettings: [.unsafeFlags(["-F", sparkleRoot, "-Xlinker", "-weak_framework", "-Xlinker", "Sparkle",
                                           "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
    ],
    swiftLanguageVersions: [.v5],
    cxxLanguageStandard: .cxx20
)
