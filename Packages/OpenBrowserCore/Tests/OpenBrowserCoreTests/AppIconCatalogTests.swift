import OpenBrowserCore
import Foundation
import Testing

struct AppIconCatalogTests {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    @Test(Upstream.issue(739)) func theBundledIconHasALightADarkAndATintedLook() throws {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("openbrowser-app-icon-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: out) }
        let compiled = try Self.run(Self.root.appendingPathComponent("scripts/compile-app-icon.sh").path, out.path)
        #expect(compiled.status == 0, "compile-app-icon.sh: \(compiled.output)")

        let plist = try #require(NSDictionary(contentsOf: out.appendingPathComponent("partial.plist")))
        #expect(plist["CFBundleIconName"] as? String == "AppIcon")

        let info = try Self.run("/usr/bin/xcrun", "--sdk", "macosx", "assetutil", "--info", out.appendingPathComponent("Assets.car").path)
        let entries = try #require(try JSONSerialization.jsonObject(with: Data(info.output.utf8)) as? [[String: Any]])
        let looks = Set(entries.filter { $0["AssetType"] as? String == "IconImageStack" && $0["Name"] as? String == "AppIcon" }
            .compactMap { $0["Appearance"] as? String })
        #expect(looks.isSuperset(of: ["NSAppearanceNameAqua", "NSAppearanceNameDarkAqua", "ISAppearanceTintable"]), "\(looks)")
    }

    @Test func everyCatalogUsesAnUnmodifiedBeyondMark() throws {
        let out = try Self.generate()
        defer { try? FileManager.default.removeItem(at: out) }
        let marks = try ["lime", "graphite", "white", "black"].map {
            try Data(contentsOf: Self.root.appendingPathComponent("brand/beyond/png/mark-\($0)/openbrowser-1024.png"))
        }
        let generated = try FileManager.default.contentsOfDirectory(at: out, includingPropertiesForKeys: nil)
        #expect(generated.count == AppIconBundle.layeredIDs.count)
        for catalog in generated + [Self.root.appendingPathComponent("resources/AppIcon.icon")] {
            let mark = try Data(contentsOf: catalog.appendingPathComponent("Assets/beyond.png"))
            #expect(marks.contains(mark), "\(catalog) contains an unexpected mark")
            let info = try Data(contentsOf: catalog.appendingPathComponent("icon.json"))
            let json = try #require(JSONSerialization.jsonObject(with: info) as? [String: Any])
            let groups = try #require(json["groups"] as? [[String: Any]])
            let layers = try #require(groups.first?["layers"] as? [[String: Any]])
            #expect(groups.count == 1 && layers.count == 1)
            #expect(layers.first?["image-name"] as? String == "beyond.png")
            let position = try #require(layers.first?["position"] as? [String: Any])
            #expect(position["translation-in-points"] as? [Int] == [0, 0])
            let scale = try #require(position["scale"] as? Double)
            #expect(0.75...0.90 ~= scale)
        }
    }

    @Test func defaultTilePairsGraphiteWithElectricLime() throws {
        let catalog = Self.root.appendingPathComponent("resources/AppIcon.icon")
        let mark = try Data(contentsOf: catalog.appendingPathComponent("Assets/beyond.png"))
        let original = try Data(contentsOf: Self.root.appendingPathComponent("brand/beyond/png/mark-lime/openbrowser-1024.png"))
        #expect(mark == original)
        let info = try Data(contentsOf: catalog.appendingPathComponent("icon.json"))
        let json = try #require(JSONSerialization.jsonObject(with: info) as? [String: Any])
        let fill = try #require(json["fill"] as? [String: String])
        #expect(fill["solid"] == "srgb:0.09804,0.10588,0.13333,1.00000")
    }

    @Test(Upstream.issue(1399)) func onlyThePicksPicturedBeforeHaveACommittedPicture() {
        for id in AppIconBundle.layeredIDs {
            let committed = FileManager.default.fileExists(
                atPath: Self.root.appendingPathComponent("resources/app-icons/\(id).png").path)
            #expect(committed == AppIconBundle.picturedBeforeLayered.contains(id), "\(id)")
        }
    }

    /// scripts/make-layered-app-icons.py's icons in a folder of their own.
    private static func generate() throws -> URL {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("openbrowser-composed-icons-\(UUID().uuidString)")
        let made = try run("/usr/bin/python3", root.appendingPathComponent("scripts/make-layered-app-icons.py").path, out.path)
        #expect(made.status == 0, "make-layered-app-icons.py: \(made.output)")
        return out
    }

    private static func run(_ tool: String, _ arguments: String...) throws -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
