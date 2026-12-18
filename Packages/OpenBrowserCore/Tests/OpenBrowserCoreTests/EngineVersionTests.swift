import OpenBrowserCore
import Testing

struct EngineVersionTests {
    @Test func theEngineIsNamedByItsChromiumVersion() {
        #expect(EngineVersion.label(chromium: "158.0.8127.37") == "Chromium 158.0.8127.37")
    }
}

struct OpenBrowserVersionTests {
    @Test(Upstream.issue(461))
    func theCopiedVersionNamesBuildAndEngine() {
        #expect(OpenBrowserVersion.line(short: "0.1.45", build: "202611161908", engine: "Chromium 158.0.8127.37")
            == "OpenBrowser 0.1.45 (202611161908) · Chromium 158.0.8127.37")
    }

    @Test func aMissingBuildOrEngineLeavesItOut() {
        #expect(OpenBrowserVersion.line(short: "0.1.45", build: "", engine: "Chromium 158.0.8127.37") == "OpenBrowser 0.1.45 · Chromium 158.0.8127.37")
        #expect(OpenBrowserVersion.line(short: "dev", build: "1", engine: "") == "OpenBrowser dev (1)")
    }
}
