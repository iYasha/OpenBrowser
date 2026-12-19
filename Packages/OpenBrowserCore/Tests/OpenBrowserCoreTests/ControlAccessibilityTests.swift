import OpenBrowserCore
import Testing

/// Every control OpenBrowser draws itself is a button VoiceOver can name and press, the keyboard can answer a popover,
/// and a light sidebar's glyphs read (F4).
struct ControlAccessibilityTests {
    /// A control is called what its tooltip says, without the shortcut's keycaps.
    @Test(arguments: [("Copy URL (⇧⌘C)", "Copy URL", ["⇧", "⌘", "C"]), ("Go Back (⌘[)", "Go Back", ["⌘", "["]),
                      ("Archive this tab (⌘W)", "Archive this tab", ["⌘", "W"]), ("Create Folder", "Create Folder", []),
                      ("Open (Not a Shortcut)", "Open (Not a Shortcut)", []), ("", "", [])])
    func aControlIsCalledWhatItsTipSays(help: String, name: String, caps: [String]) {
        #expect(ControlAccessibility.name(help: help) == name)
        #expect(ControlAccessibility.splitShortcut(help).text == name)
        #expect(ControlAccessibility.splitShortcut(help).caps == caps)
    }

    /// Return presses a popover's primary button and Esc closes it; ⌘. too, as in a sheet. Return with ⌘ or ⌥ is
    /// someone else's shortcut.
    @Test
    func returnIsThePrimaryAndEscCancels() {
        #expect(ControlAccessibility.popoverKey(keyCode: 36, modifiers: []) == .primary)
        #expect(ControlAccessibility.popoverKey(keyCode: 76, modifiers: []) == .primary)
        #expect(ControlAccessibility.popoverKey(keyCode: 53, modifiers: []) == .cancel)
        #expect(ControlAccessibility.popoverKey(keyCode: 47, modifiers: [.command]) == .cancel)
        #expect(ControlAccessibility.popoverKey(keyCode: 36, modifiers: [.command]) == nil)
        #expect(ControlAccessibility.popoverKey(keyCode: 36, modifiers: [.option]) == nil)
        #expect(ControlAccessibility.popoverKey(keyCode: 49, modifiers: []) == nil)
        #expect(ControlAccessibility.popoverKey(keyCode: 47, modifiers: []) == nil)
    }

    /// The ⌃Tab switcher says where it is as it moves: the tab's title and its place, "GitHub, 2 of 5".
    @Test
    func theSwitcherSaysTheTabAndItsPlace() {
        #expect(ControlAccessibility.switcherAnnouncement(title: "GitHub", index: 1, count: 5) == "GitHub, 2 of 5")
        #expect(ControlAccessibility.switcherAnnouncement(title: "", index: 0, count: 1) == "Untitled, 1 of 1")
    }

    /// Ask on Page's button is called Ask, as it reads; it said "Submit".
    @Test
    func askIsCalledAsk() {
        #expect(ControlAccessibility.askButtonName == "Ask")
    }

    /// An address field is a button that edits the address, named as the toolbar's is: "Address, <address>", "Address"
    /// with none; a page that isn't secure says so after it.
    @Test
    func anAddressIsAButtonNamedForItsAddress() {
        #expect(ControlAccessibility.addressName("https://github.com/") == "Address, https://github.com/")
        #expect(ControlAccessibility.addressName("") == "Address")
        #expect(ControlAccessibility.addressName("example.com", notSecure: true) == "Address, example.com, Not Secure")
    }

    /// The Little Window's controls have no tips: their names are Little Arc's labels.
    @Test
    func theLittleWindowsControlsAreNamed() {
        #expect(ControlAccessibility.littleCopyLinkName == "Copy Link")
        #expect(ControlAccessibility.littleExtensionsName == "Extensions")
        #expect(ControlAccessibility.littleOpenName(space: "Studio") == "Open in Studio")
        #expect(ControlAccessibility.littleMoveName == "Open in Another Space")
        #expect(ControlAccessibility.littleProfileName("Work") == "Profile, Work")
    }

    /// The dock's + opens the menu that makes a space, a folder, a tab…; it had no tip and no name.
    @Test
    func theDocksPlusHasAName() {
        #expect(ControlAccessibility.dockPlusName == "New…")
        #expect(ControlAccessibility.spaceMenuName == "Space Options")
    }
}

/// A tab's row offers what its buttons do, which show only under the pointer: close it as its ✕ or − does, and mute
/// or unmute it while it plays or is muted.
struct TabRowAccessibilityTests {
    @Test
    func theRowOffersItsCloseAndItsSound() {
        let archive = SidebarClose.tab(pinned: false, current: true, navigatedAway: false, peeked: false)
        #expect(SidebarRowAccessibility.tabActions(close: archive, muted: false, audible: false) == ["Archive this tab"])
        let keep = SidebarClose.tab(pinned: true, current: true, navigatedAway: false, peeked: false)
        #expect(SidebarRowAccessibility.tabActions(close: keep, muted: false, audible: true) == ["Close and Keep Pinned", "Mute Tab"])
        #expect(SidebarRowAccessibility.tabActions(close: keep, muted: true, audible: false) == ["Close and Keep Pinned", "Unmute Tab"])
        #expect(SidebarRowAccessibility.tabActions(close: nil, muted: false, audible: false).isEmpty)
    }
}

/// A light space's sidebar glyphs (Create Folder, the Library, +, a header's buttons) read at black 0.59 while the
/// window is in front, as Arc's header glyphs do, not at 0.26, Arc's tone for a window in the background, which is 1.9:1
/// on white. Increase Contrast takes them to 0.75. Dark spaces keep Arc's white 0.55.
struct SidebarGlyphToneTests {
    static let white: AskOnPageTone.RGB = (1, 1, 1)

    static func over(_ tone: SidebarTones.Tone, _ bg: AskOnPageTone.RGB) -> AskOnPageTone.RGB {
        let ink = tone.white ? 1.0 : 0.0
        func mix(_ c: Double) -> Double { ink * tone.alpha + c * (1 - tone.alpha) }
        return (mix(bg.r), mix(bg.g), mix(bg.b))
    }

    @Test
    func lightGlyphsReadWhileTheWindowIsInFront() {
        let front = SidebarTones.glyph(dark: false, active: true, increaseContrast: false)
        #expect(front == .init(white: false, alpha: 0.59))
        #expect(AskOnPageTone.contrast(Self.over(front, Self.white), Self.white) >= 5.4)
        // On a tinted light space too, above the 3:1 a control's glyph needs (WCAG 1.4.11).
        for (r, g, b) in [(244, 241, 250), (233, 228, 247), (227, 238, 249), (237, 235, 230)] {
            let bg: AskOnPageTone.RGB = (Double(r) / 255, Double(g) / 255, Double(b) / 255)
            #expect(AskOnPageTone.contrast(Self.over(front, bg), bg) >= 4.5, "\(r) \(g) \(b)")
        }
    }

    @Test
    func theBackgroundToneIsArcsAndOnlyInTheBackground() {
        let back = SidebarTones.glyph(dark: false, active: false, increaseContrast: false)
        #expect(back == .init(white: false, alpha: 0.26))
        #expect(AskOnPageTone.contrast(Self.over(back, Self.white), Self.white) < 2)
    }

    @Test
    func increaseContrastDarkensThemFurther() {
        for active in [true, false] {
            let t = SidebarTones.glyph(dark: false, active: active, increaseContrast: true)
            #expect(t == .init(white: false, alpha: 0.75))
            #expect(AskOnPageTone.contrast(Self.over(t, Self.white), Self.white) >= 9)
        }
        #expect(SidebarTones.glyph(dark: true, active: true, increaseContrast: true) == .init(white: true, alpha: 0.75))
    }

    @Test
    func darkSpacesKeepArcsTone() {
        for active in [true, false] {
            #expect(SidebarTones.glyph(dark: true, active: active, increaseContrast: false) == .init(white: true, alpha: 0.55))
        }
    }
}
