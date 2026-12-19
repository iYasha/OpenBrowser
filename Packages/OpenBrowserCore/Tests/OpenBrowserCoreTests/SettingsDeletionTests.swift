import OpenBrowserCore
import Foundation
import Testing

/// Settings' one-click deletes (Ivan, Dec 2026): what can be put back goes at once and a toast offers Undo; what can't asks
/// first, in a dialog that names what goes, from a button whose title ends in "…".
struct SettingsDeletionTests {
    /// Every delete in Settings does one or the other: none removes something for good at one click.
    @Test(arguments: SettingsDeletion.allCases)
    func everyDeleteAsksOrOffersUndo(deletion: SettingsDeletion) {
        #expect(deletion.asksFirst == !deletion.isReversible)
        #expect(deletion.buttonTitle.hasSuffix("…") == deletion.asksFirst, "\(deletion.buttonTitle)")
        #expect((deletion.confirmTitle != nil) == deletion.asksFirst)
        #expect(deletion.confirmTitle?.hasSuffix("…") != true, "the dialog's button acts; it opens nothing more")
    }

    /// An unpacked copy's folder goes to the Trash, so it comes back; a container's cookies and site data and the
    /// shortcuts someone recorded don't.
    @Test func whatComesBack() {
        #expect(SettingsDeletion.extensionCopy.isReversible)
        #expect(!SettingsDeletion.container.isReversible)
        #expect(!SettingsDeletion.allShortcuts.isReversible)
        #expect(SettingsDeletion.extensionCopy.buttonTitle == "Remove")
        #expect(SettingsDeletion.container.buttonTitle == "Remove…")
        #expect(SettingsDeletion.allShortcuts.buttonTitle == "Reset All Shortcuts…")
    }

    /// The toast says where the folder went, and offers Undo only when the Trash took it.
    @Test func extensionCopyToast() {
        #expect(SettingsDeletion.extensionCopyRemoved("uBlock Origin", inTrash: true) == "Moved “uBlock Origin” to the Trash")
        #expect(SettingsDeletion.extensionCopyRemoved("uBlock Origin", inTrash: false) == "Couldn’t move “uBlock Origin” to the Trash")
        #expect(SettingsDeletion.extensionCopyRestored("uBlock Origin") == "Put “uBlock Origin” back")
        #expect(SettingsDeletion.undo == "Undo")
    }

    /// The container dialog names the container, how many of its tabs leave it, and that its sign-ins go for good.
    @Test func containerDialog() {
        #expect(SettingsDeletion.containerTitle("Work") == "Remove the “Work” container?")
        #expect(SettingsDeletion.containerTitle(" ") == "Remove this container?", "its name field emptied")
        #expect(SettingsDeletion.containerMessage(tabs: 0)
                == "Its cookies and site data are deleted the next time OpenBrowser opens. This can’t be undone.")
        #expect(SettingsDeletion.containerMessage(tabs: 1)
                == "Its tab goes back to its space’s profile, and its cookies and site data are deleted the next time OpenBrowser opens. This can’t be undone.")
        #expect(SettingsDeletion.containerMessage(tabs: 3)
                == "Its 3 tabs go back to their space’s profile, and its cookies and site data are deleted the next time OpenBrowser opens. This can’t be undone.")
        #expect(SettingsDeletion.container.confirmTitle == "Remove")
    }

    /// The shortcuts dialog counts the custom shortcuts that go.
    @Test func shortcutsDialog() {
        #expect(SettingsDeletion.shortcutsTitle(custom: 1) == "Reset 1 custom shortcut?")
        #expect(SettingsDeletion.shortcutsTitle(custom: 4) == "Reset 4 custom shortcuts?")
        #expect(SettingsDeletion.shortcutsMessage(custom: 1)
                == "It goes back to OpenBrowser’s default, with who gets its keys when a page wants them too. This can’t be undone.")
        #expect(SettingsDeletion.shortcutsMessage(custom: 4)
                == "They go back to OpenBrowser’s defaults, with who gets their keys when a page wants them too. This can’t be undone.")
        #expect(SettingsDeletion.allShortcuts.confirmTitle == "Reset")
        // The pane spells the button out, so Settings search finds it by the title it shows.
        #expect(SettingsIndex.entries.contains { $0.tab == .shortcuts && $0.title == SettingsDeletion.allShortcuts.buttonTitle })
    }
}
