import OpenBrowserCEF
import SwiftUI

// Settings ▸ Advanced (System until UI/UX audit S1): OpenBrowser on this Mac, in pages down the left (Pacct's mockups,
// Discord #general, 11 Dec 2026): About (the version, updates and Chrome's settings), Environment (sounds and touch,
// windows, memory and power) and Reports (PerformancePane). How OpenBrowser opens and quits is on General ▸ Startup &
// quitting, the page engine's switches on Extensions and General.

/// Advanced ▸ About: the version, updates and Arc's More Settings….
struct SystemAboutPage: View {
    let actions: SettingsActions
    @Environment(SidebarStore.self) private var store
    private let system = SystemIntegration.shared
    private static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"

    var body: some View {
        @Bindable var store = store
        @Bindable var updater = SoftwareUpdater.shared
        SettingsCardPane {
            SettingsFeatureCard {
                HStack(spacing: 14) {
                    BrandMark(size: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        // A click copies the version with its build and engine, for a bug report (GitHub #461).
                        Button(action: actions.copyVersion) {
                            Text(L10n.tr("OpenBrowser \(Self.version)")).font(.system(size: 14, weight: .semibold))
                        }
                        .buttonStyle(.plain)
                        .help(L10n.tr("Copy the OpenBrowser version"))
                        .editorPointer(.link)
                        Text(EngineVersion.label(chromium: OpenBrowserCEFRuntime.chromiumVersion()))
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                        Text(AppPaths.supportDir.path).font(.system(size: 11)).foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
            }
            .settingsSearchTarget("About")

            SettingsHeader("Updates").padding(.top, 20)
            SettingsFeatureCard {
                // Arc's General ▸ "Automatically update my Arc".
                SettingsToggleRow("Automatically update OpenBrowser",
                                  detail: "Download updates in the background and install them on restart.",
                                  isOn: $updater.automaticallyUpdates)
                    .disabled(!updater.isAvailable).opacity(updater.isAvailable ? 1 : 0.5)
                SettingsCardDivider()
                SettingsUpdateRow(updater: updater)
                    .settingsSearchTarget(L10n.tr("Check for Updates…"))
                SettingsCardDivider()
                // GitHub #476, not in Arc: a version that breaks something stays on New until it's fixed.
                SettingsPlainRow("Update channel",
                                 detail: "New gets each version first. Stable gets it once it has held up.",
                                 trailing: {
                                     Picker(L10n.tr("Update channel"), selection: $updater.channel) {
                                         ForEach(UpdateChannel.allCases, id: \.self) { Text($0.title).tag($0) }
                                     }
                                     .labelsHidden().fixedSize()
                                     .disabled(!updater.isAvailable)
                                 }) {
                    // Sparkle never installs an older version: going back to Stable now is a download.
                    if let stable = updater.olderStable, let diskImage = stable.diskImageURL {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L10n.tr("Stable is OpenBrowser \(stable.version). This Mac stays on OpenBrowser \(Self.version) until Stable passes it, or you can install Stable now."))
                                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            Button(L10n.tr("Download OpenBrowser \(stable.version)")) { actions.openURL(diskImage) }
                        }
                    }
                }
                .onAppear { updater.lookUpStable() }
            }

            // Arc's Advanced button; its other one, Reset Translated-site Prompts, is with Translation on Privacy (UI/UX
            // audit S1).
            HStack(spacing: 16) {
                Button(L10n.tr("More Settings…")) { actions.openURL("chrome://settings") }
                Spacer(minLength: 0)
            }
            .padding(.top, 20)
        }
        .onAppear { system.refreshSoon() }
    }
}

/// One row throughout a manual check, including the download and the choice to restart.
private struct SettingsUpdateRow: View {
    let updater: SoftwareUpdater

    var body: some View {
        let phase = updater.phase
        let status = phase.status ?? updater.lastCheckSummary
        SettingsCardRow {
            if let action = phase.action {
                Button(action.rawValue) { updater.performUpdateAction(action) }
                    .disabled(action == .check && !updater.isAvailable)
                    .fixedSize()
                    .clickTarget("Settings " + action.rawValue)
            }
            switch phase {
            case .downloading(let received, let expected) where expected > 0:
                ProgressView(value: Double(received), total: Double(expected)).frame(width: 100)
            case .checking, .downloading, .extracting, .installing:
                ProgressView().controlSize(.small)
            default: EmptyView()
            }
            Text(status)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .help(status)
        } trailing: {
            if case .found = phase {
                Button("Release Notes", action: updater.showFoundUpdate).buttonStyle(.link)
                Button("Later") { updater.dismissWindowAction() }
            } else if case .failed = phase {
                Button("Download Manually", action: updater.openDownloadPage).buttonStyle(.link)
            }
        }
    }
}

/// Advanced ▸ Environment: sounds and touch, windows, memory and power.
struct SystemEnvironmentPage: View {
    @Environment(SidebarStore.self) private var store
    @State private var showsKeepActiveSites = false

    var body: some View {
        @Bindable var store = store
        SettingsCardPane {
            // Arc's Advanced, its first card.
            SettingsCard {
                SettingsTileRow("Play OpenBrowser sound effects", symbol: "speaker.wave.2.fill", tile: .blue, isOn: $store.settings.soundEffects)
                SettingsCardDivider()
                SettingsTileRow("Haptic feedback when reordering tabs or resizing", symbol: "hand.tap.fill", tile: .blue, isOn: $store.settings.hapticFeedbackOnReorder)
                SettingsCardDivider()
                // GitHub #1392, not in Arc: the ticks of a sideways swipe between spaces, and of the new-space ring.
                SettingsTileRow("Haptic feedback when switching spaces", symbol: "hand.tap.fill", tile: .blue, isOn: $store.settings.hapticFeedbackOnSpaceSwipe)
                SettingsCardDivider()
                SettingsTileRow("Haptic feedback when editing themes", symbol: "hand.tap.fill", tile: .blue, isOn: $store.settings.hapticFeedbackOnThemeEdit)
                SettingsCardDivider()
                // GitHub #1003, not in Arc: off, a sideways swipe or wheel over the sidebar (a Magic Mouse's drift) switches nothing.
                SettingsTileRow("Swipe between spaces in the sidebar", symbol: "hand.draw.fill", tile: .blue, isOn: $store.settings.swipeBetweenSpaces)
            }

            // Arc's Advanced ▸ "Allow window dragging from the top of webpages" (it was among System ▸ About's opening and
            // quitting rows until UI/UX audit S1). The Web engine card's rows went to Extensions and General.
            SettingsHeader("Windows").padding(.top, 20)
            SettingsFeatureCard {
                SettingsToggleRow("Allow window dragging from the top of webpages",
                                  detail: "A drag near the top of a page moves the window.",
                                  isOn: $store.settings.pageTopWindowDrag)
            }

            SettingsHeader("Memory").padding(.top, 20)
            SettingsFeatureCard {
                // Tab sleeping (GitHub #153): Arc's 4 hours and nothing more unless you ask.
                SettingsToggleRow("Free memory from unused tabs",
                                  detail: "Unused tabs are freed from memory and reload when opened.",
                                  isOn: $store.settings.tabSleepTimerEnabled) {
                    SettingsInlinePicker(label: "After", selection: $store.settings.tabSleepAfter, enabled: store.settings.tabSleepTimerEnabled) {
                        ForEach(TabSleepThreshold.allCases) { Text($0.label).tag($0) }
                    }
                }
                SettingsCardDivider()
                SettingsToggleRow("Free memory when the Mac runs short",
                                  detail: "When memory runs short, the longest-hidden tabs are freed.",
                                  isOn: $store.settings.tabSleepForMemory) {
                    SettingsInlinePicker(label: "When", selection: $store.settings.tabSleepMemoryLevel, enabled: store.settings.tabSleepForMemory) {
                        ForEach(TabSleepMemoryLevel.allCases) { Text(L10n.lookup($0.label)).tag($0) }
                    }
                }
                SettingsCardDivider()
                // #458: Arc's (and Chrome's) list at arc://settings/performance.
                SettingsPlainRow("Always keep these sites active", detail: keepActiveDetail) {
                    Button(L10n.tr("Sites…")) { showsKeepActiveSites = true }
                }
            }
            SettingsFootnote(tabSleepNote)

            SettingsHeader("Power").padding(.top, 20)
            SettingsFeatureCard {
                // GitHub #1068, not in Arc: the see-through window's shadow kept macOS redrawing an idle window on some Macs.
                SettingsPlainRow("Power saving mode",
                                 detail: "Windows drop their shadow to save power.",
                                 trailing: {
                                     Picker(L10n.tr("Power saving mode"), selection: $store.settings.powerSaving) {
                                         ForEach(PowerSaving.allCases, id: \.self) { Text($0.title).tag($0) }
                                     }
                                     .labelsHidden().fixedSize()
                                 })
            }
        }
        .sheet(isPresented: $showsKeepActiveSites) { KeepActiveSitesView().environment(store) }
    }

    private var keepActiveDetail: String {
        let n = store.settings.keepActiveSites.count
        guard n > 0 else { return L10n.tr("These sites never go to sleep.") }
        let listed = L10n.plural("%lld sites listed.", one: "%lld site listed.", n)
        return L10n.tr("These sites never go to sleep. \(listed)")
    }

    /// Says which tabs stay in memory, before the user finds out.
    private var tabSleepNote: String {
        let s = store.settings
        var note = L10n.tr("Tabs playing sound, recording or holding text you typed stay in memory.")
        if s.tabSleepTimerEnabled, TabSleepPolicy.timer(s.tabSleepAfter).keepsRecentTabs {
            note += s.tabSleepForMemory ? L10n.tr(" So do the 10 tabs you used last, unless the Mac is short of memory.") : L10n.tr(" So do the 10 tabs you used last.")
        }
        // #458: Chrome's urgent discarding takes kept sites after every other tab; say so where it applies.
        if !s.keepActiveSites.isEmpty, s.tabSleepForMemory {
            note += L10n.tr(" Sites you keep active are the last to go when the Mac is short of memory.")
        }
        return note
    }
}

/// Arc's "Reset Translated-site Prompts", which says nothing when it is done: the label turns to "Done"
/// for two seconds instead. On Privacy ▸ Translation (UI/UX audit S1).
struct ResetTranslatedSitesButton: View {
    let reset: () -> Void
    @State private var done = false

    var body: some View {
        Button(done ? L10n.tr("Done") : L10n.tr("Reset Translated-site Prompts")) {
            reset()
            done = true
            Task { try? await Task.sleep(for: .seconds(2)); done = false }
        }
        .disabled(done)
    }
}
