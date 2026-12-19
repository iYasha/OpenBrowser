import CoreGraphics
import OpenBrowserCore
import Testing

/// One key cap wherever a hint names a key (UI audit C4): two flat sizes and ⌘T's field hint.
@Suite struct KeyCapSpecTests {
    @Test func theTwoSizesAreTwentyAndTwentySixWithAQuarterForCorners() {
        #expect(KeyCapSpec.inline.height == 20)
        #expect(KeyCapSpec.large.height == 26)
        for spec in [KeyCapSpec.inline, .large] {
            #expect(spec.radius == spec.height * 0.25)
            // One ink wash, so a cap in a toast and one in a button are the same grey on the same ground.
            #expect(spec.fill == 0.10)
        }
        #expect(KeyCapSpec.inline.textSize < KeyCapSpec.large.textSize)
    }

    @Test func theFieldHintIsCommandTsBarAsArcDrawsIt() {
        let field = KeyCapSpec.field
        #expect(field.height == 23)
        #expect(field.radius == 6)
        #expect(field.padding == 4)
        #expect(field.fill == 0.04)
        #expect(field.glyph == 0.67)
        #expect(field.textSize == 13)
    }

    @Test func aCapIsNeverNarrowerThanTall() {
        // A single glyph (⌘, ↩) is square; a word grows by its padding either side.
        #expect(KeyCapSpec.large.width(text: 9) == 26)
        #expect(KeyCapSpec.inline.width(text: 4) == 20)
        #expect(KeyCapSpec.large.width(text: 30.2) == CGFloat(31 + 16))
        #expect(KeyCapSpec.field.width(text: 24) == 32)
    }

    @Test func tabIsSpelledOut() {
        #expect(KeyCapSpec.title("⇥") == "Tab")
        #expect(KeyCapSpec.title("↩") == "↩")
        #expect(KeyCapSpec.title("⌘S") == "⌘S")
    }
}
