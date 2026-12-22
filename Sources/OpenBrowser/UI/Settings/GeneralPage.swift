import SwiftUI

// Settings ▸ General: the big choices (Victor, 11 Dec 2026: "the default settings out in a general tab, like the engine,
// address bar"): where the address bar goes, OpenBrowser as the default browser, the web and search engines and what ⌘T
// opens, on Basics; how OpenBrowser starts and quits on Startup & quitting (UI/UX audit S1: those rows were on General,
// Tabs & Links ▸ Behavior and System ▸ About). Everything past them sits on the page of what it changes.

/// General ▸ Basics.
struct GeneralPage: View {
    @Environment(SidebarStore.self) private var store
    @State private var webEngine = PageEngines.defaultEngine
    @State private var showsSiteEngines = false
    private let system = SystemIntegration.shared

    var body: some View {
        @Bindable var store = store
        SettingsCardPane {
            // #305: onboarding's "Choose where the address bar goes". Arc keeps it in View ▸ Show Toolbar.
            SettingsHeader("Address bar")
            SettingsFeatureCard {
                HStack(spacing: 12) {
                    ForEach(AddressBarPlacement.allCases, id: \.self) { placement in
                        AddressBarTile(placement: placement, selection: $store.settings.addressBarPlacement)
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity)
            }
            .settingsSearchTarget("Address bar")
            SettingsFootnote("\(KeyBindingRegistry.shared.action("toggleToolbar")?.primary?.display ?? "⇧⌘D") switches it too.")

            // Victor, 4 Dec 2026, after Dia (not in Arc): what ⌘T opens (OpenBrowserCore HomePage). Only Home Page shows the page, in
            // a window with no tab too; Command Bar is Arc throughout (Victor, 12 Dec 2026).
            SettingsHeader("New tab opens").padding(.top, 20)
            SettingsFeatureCard {
                HStack(spacing: 12) {
                    ForEach(NewTabOpens.allCases, id: \.self) { choice in
                        NewTabOpensTile(choice: choice, selection: $store.settings.newTabOpens)
                    }
                }
                .padding(.top, 12)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity)
            }
            // Web Page (#2008): the address ⌘T's tab loads; empty is Chrome's new tab page, which an extension can replace.
            if store.settings.newTabOpens == .webPage {
                SettingsFeatureCard {
                    SettingsPlainRow("Web page", detail: "Leave it empty for an extension’s new tab page.", trailing: {
                        TextField("", text: $store.settings.newTabPageAddress, prompt: Text(NewTabPage.chromeNewTab))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 200)
                            .accessibilityLabel(L10n.tr("New tab web page"))
                    })
                }
                .padding(.top, 8)
            } else {
                SettingsFootnote("Right-click the Home Page to add your own sites.")
            }

            SettingsHeader("Browsing").padding(.top, 20)
            SettingsFeatureCard {
                SettingsPlainRow("Default browser",
                                 detail: DefaultBrowserWording.detail(isDefault: system.isDefaultBrowser, current: system.defaultBrowserName),
                                 trailing: {
                    if system.isDefaultBrowser {
                        Label(L10n.tr("Default"), systemImage: "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(.secondary)
                    } else {
                        Button(DefaultBrowserWording.button(prompting: system.isPromptingDefault)) {
                            Task { await system.makeDefaultBrowser() }
                        }
                        .disabled(system.isPromptingDefault)
                    }
                })
                SettingsCardDivider()
                // Arc: Settings ▸ Profiles ▸ Default Search Engine, each profile its own (#1057). Here the Default
                // profile's; Profiles sets the others'.
                SettingsPlainRow("Search engine",
                                 detail: store.profiles.isEmpty
                                     ? L10n.tr("What the command bar searches with.")
                                     : L10n.tr("What \(store.defaultProfileName ?? "Default") searches with. Profiles sets the rest."),
                                 trailing: { SearchEnginePicker(store: store, profileID: nil) })
                SettingsCardDivider()
                SettingsPlainRow("Web engine", detail: webEngine == .chromium
                                     ? L10n.tr("Chromium, with WebKit for protected video like Netflix.")
                                     : L10n.tr("Safari’s engine. Extensions don’t run there."),
                                 trailing: {
                    WebEngineMenu(engine: Binding(get: { webEngine }, set: { webEngine = $0; PageEngines.setDefaultEngine($0) }))
                        .fixedSize()
                })
                SettingsCardDivider()
                // GitHub #1203, not in Arc: Chromium or Safari's engine for any site, set in its Site Control Center. Beside
                // the Web engine menu since UI/UX audit S1 (it was on System ▸ Environment).
                SettingsPlainRow("Sites with their own engine",
                                 detail: "Sites you moved to Safari’s engine or back.",
                                 trailing: { Button("Sites…") { showsSiteEngines = true } })
            }
        }
        .sheet(isPresented: $showsSiteEngines) { SiteEnginesView() }
        .onAppear { system.refreshSoon() }
    }
}

/// General ▸ Startup & quitting: how OpenBrowser opens, its pinned tabs then, the Dock, and what ⌘Q does. Arc keeps these
/// on General and Advanced; OpenBrowser had them on General, Tabs & Links ▸ Behavior and System ▸ About until UI/UX audit S1.
struct StartupPage: View {
    @Environment(SidebarStore.self) private var store
    @State private var error: String?
    private let system = SystemIntegration.shared

    var body: some View {
        @Bindable var store = store
        let newLittleWindow = KeyBindingRegistry.shared.action("newLittleWindow")?.primary?.display ?? "⌥⌘N"
        SettingsCardPane {
            SettingsHeader("When OpenBrowser opens")
            SettingsFeatureCard {
                SettingsToggleRow("Open OpenBrowser at login",
                                  detail: "OpenBrowser opens by itself when you log in to your Mac.",
                                  isOn: Binding(get: { system.launchesAtLogin }, set: { error = system.setLaunchAtLogin($0) }))
                SettingsCardDivider()
                // Arc's Advanced ▸ "When opening Arc, restore windows from previous session".
                SettingsToggleRow("Restore windows from the last session",
                                  detail: "Reopen every window you had open when you quit.",
                                  isOn: $store.settings.restoreWindows)
                SettingsCardDivider()
                // Not in Arc (X DM 7 Nov 2026): Arc opens on the tab in use last.
                SettingsToggleRow("Start on a new tab",
                                  detail: "When OpenBrowser opens, it starts on a new tab instead of the tab you used last.",
                                  isOn: $store.settings.startOnNewTab)
                SettingsCardDivider()
                // Not in Arc (Zen's; asked on X, Victor 5 Dec 2026): Arc keeps each pinned tab where it was (PinnedLaunchReset).
                SettingsToggleRow("Reset pinned tabs when OpenBrowser opens",
                                  detail: "",
                                  isOn: $store.settings.resetPinnedTabsOnLaunch)
                SettingsCardDivider()
                // Not in Arc (asked by a Zen user, GitHub #1283): Arc loads a pinned tab when it's first opened (PinnedLaunchLoad).
                SettingsToggleRow("Load pinned tabs when OpenBrowser opens",
                                  detail: "In the background.",
                                  isOn: $store.settings.loadPinnedTabsOnLaunch)
            }
            if let error { SettingsFootnote(error).foregroundStyle(.red) }

            // Arc's General ▸ Warn before quitting with Dia's onboarding Dock question, on System ▸ About until UI/UX audit S1.
            SettingsHeader("Dock and quitting").padding(.top, 20)
            SettingsFeatureCard {
                // Read only: OpenBrowser never rewrites or restarts the Dock (#1962), so the Dock's own Keep in Dock adds it.
                SettingsPlainRow("Dock",
                                 detail: system.isInDock ? "OpenBrowser is in the Dock." : DockTiles.keepInDockHint,
                                 trailing: {
                    if system.isInDock {
                        Label("In the Dock", systemImage: "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                })
                SettingsCardDivider()
                // Arc's General ▸ "Warn before quitting". Off while Keep OpenBrowser in the menu bar is on: say so rather than
                // leave a greyed switch to puzzle over.
                SettingsToggleRow("Warn before quitting",
                                  detail: store.settings.keepInMenuBar
                                      ? "Off while OpenBrowser stays in the menu bar, where ⌘Q leaves it."
                                      : "⌘Q asks “Quit OpenBrowser?” first.",
                                  isOn: $store.settings.warnBeforeQuitting)
                    .disabled(store.settings.keepInMenuBar).opacity(store.settings.keepInMenuBar ? 0.5 : 1)
                SettingsCardDivider()
                // GitHub #231, not in Arc: ⌘Q puts OpenBrowser in the menu bar instead of quitting.
                SettingsToggleRow("Keep OpenBrowser in the menu bar",
                                  detail: "⌘Q keeps OpenBrowser in the menu bar, so \(newLittleWindow) opens at once.",
                                  isOn: $store.settings.keepInMenuBar)
            }
        }
        .onAppear { system.refreshSoon() }
    }
}

/// One of the two address bar layouts: its Settings picture with the ring when picked, its name and where that puts
/// the address bar underneath. Onboarding keeps Dia's grey TabLayout artwork (LayoutArt); here it is drawn like the
/// pictures under it (Victor, 14 Dec 2026: the one choice on General without a colour picture).
struct AddressBarTile: View {
    let placement: AddressBarPlacement
    @Binding var selection: AddressBarPlacement

    /// VoiceOver's name for the tile: a whole sentence for each, as a language can't always lower-case one into another.
    private var spoken: String {
        switch placement {
        case .sidebar: L10n.tr("\(placement.title): the address bar at the top of the sidebar")
        case .toolbar: L10n.tr("\(placement.title): the address bar in a toolbar above the page")
        }
    }

    var body: some View {
        PictureChoiceTile(group: "Address bar", title: placement.title, detail: placement.detail,
                          label: spoken,
                          selected: selection == placement, choose: { selection = placement }) {
            if placement == .toolbar { SettingsArt.addressBarToolbar } else { SettingsArt.addressBarSidebar }
        }
    }
}

/// One of "New tab opens"'s two choices: a picture of what ⌘T does, its name and a line under it.
private struct NewTabOpensTile: View {
    let choice: NewTabOpens
    @Binding var selection: NewTabOpens

    var body: some View {
        let (title, detail, opens): (String, String, String) = switch choice {
        case .commandBar: (L10n.tr("Command Bar"), L10n.tr("Over the page, as in Arc"), L10n.tr("the command bar over the page"))
        case .homePage: (L10n.tr("Home Page"), L10n.tr("A New Tab with search, as in Dia"), L10n.tr("a New Tab with the home page"))
        case .webPage: (L10n.tr("Web Page"), L10n.tr("A page or an extension’s"), L10n.tr("a new tab with your page"))
        }
        PictureChoiceTile(group: "New tab opens", title: title, detail: detail, label: L10n.tr("\(title): ⌘T opens \(opens)"),
                          selected: selection == choice, choose: { selection = choice }) {
            switch choice {
            case .commandBar: SettingsArt.newTabCommandBar
            case .homePage: SettingsArt.newTabHomePage
            case .webPage: SettingsArt.newTabWebPage
            }
        }
    }
}

/// A choice of one of General's picture pairs: an 88×56 Settings picture drawn larger, the ring round it when it is
/// the one picked, its name and a line under it. It shows in `openbrowser://debug?settingsPictures` as "<group> ▸ <title>".
private struct PictureChoiceTile<Picture: View>: View {
    let group: String
    let title: String
    let detail: String
    let label: String
    let selected: Bool
    let choose: () -> Void
    @ViewBuilder let picture: Picture

    private static var scale: CGFloat { 1.7 }
    private static var ringWidth: CGFloat { 2.5 }
    private static var ringGap: CGFloat { 3 }

    var body: some View {
        let row = "\(group) ▸ \(title)"
        VStack(spacing: 4) {
            picture
                .onAppear { SettingsShownRows.appeared(row); SettingsShownRows.pictureAppeared(row) }
                .onDisappear { SettingsShownRows.disappeared(row); SettingsShownRows.pictureDisappeared(row) }
                .scaleEffect(Self.scale, anchor: .topLeading)
                .frame(width: 88 * Self.scale, height: 56 * Self.scale, alignment: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.1), lineWidth: 1))
                // The chosen one: the App Icon picker's ring in Settings' blue, a gap out from the picture (Victor, 11 Dec
                // 2026: a line on the picture's edge didn't show which was picked).
                .padding(Self.ringGap + Self.ringWidth)
                .overlay(RoundedRectangle(cornerRadius: 8 + Self.ringGap + Self.ringWidth, style: .continuous)
                    .strokeBorder(Color.settingsAccent, lineWidth: Self.ringWidth)
                    .opacity(selected ? 1 : 0))
            Text(title).font(.system(size: 13, weight: selected ? .semibold : .regular))
            Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { choose() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { choose() }
    }
}
