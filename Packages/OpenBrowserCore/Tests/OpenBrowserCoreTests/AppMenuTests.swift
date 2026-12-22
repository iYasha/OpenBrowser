import OpenBrowserCore
import Testing

/// The OpenBrowser menu has Arc's rows: Share OpenBrowser right under Settings…, where Arc's app menu has Share Arc, above Set as
/// Default Browser (Arc 1.170, read over Accessibility).
struct AppMenuTests {
    @Test func shareOpenBrowserSitsWhereArcsShareArcDoes() {
        let first = AppMenu.sections[0]
        #expect(Array(first.prefix(3)) == ["settings", "shareOpenBrowser", "setDefaultBrowser"])
        #expect(AppMenu.sections.flatMap { $0 }.filter { $0 == "shareOpenBrowser" }.count == 1, "one Share OpenBrowser row")
        #expect(ShareOpenBrowser.menuTitle == "Share OpenBrowser")
    }

    @Test func importAndUpdatesKeepTheirSection() {
        #expect(AppMenu.sections.count == 2)
        #expect(AppMenu.sections[1].first == "importData")
        #expect(AppMenu.sections[1].last == "checkForUpdates")
    }
}

/// Services ▸ ends the import-and-updates section, under Check for Updates…, as in Arc 1.178.2's app menu (read over
/// Accessibility). The app registers it as AppKit's Services menu (scenario services-menu).
struct AppMenuServicesTests {
    @Test(Upstream.issue(2205))
    func servicesEndsTheUpdatesSection() {
        #expect(AppMenu.sections[AppMenu.servicesAfterSection].last == "checkForUpdates")
        #expect(AppMenu.servicesTitle == "Services")
    }
}
