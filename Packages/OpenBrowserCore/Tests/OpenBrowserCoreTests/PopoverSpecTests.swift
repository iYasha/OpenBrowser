import CoreGraphics
import Testing
@testable import OpenBrowserCore

/// Translate, Notify Me and Reader's Aa drop from the same toolbar, so they are one family (UI audit C3).
struct PopoverSpecTests {
    @Test func everyPopoverIsTheSameWidthAndInset() {
        #expect(PopoverSpec.width == 236)
        #expect(PopoverSpec.inset == 12)
        #expect(PopoverSpec.contentWidth == 212)
        #expect(PopoverSpec.textSize == 13)
        #expect(PopoverSpec.badge == 30)
        #expect(PopoverSpec.buttonHeight == 32 && PopoverSpec.buttonRadius == 8)
    }

    /// Two buttons fill the row between the insets, 8 pt apart, the same width.
    @Test func twoButtonsShareTheRow() {
        let (leading, trailing) = PopoverSpec.pair(top: 50)
        #expect(leading.minX == PopoverSpec.inset && trailing.maxX == PopoverSpec.width - PopoverSpec.inset)
        #expect(trailing.minX - leading.maxX == PopoverSpec.buttonGap)
        #expect(leading.width == trailing.width && leading.width == 102)
        #expect(leading.minY == 50 && leading.height == 32 && trailing.minY == 50)
    }

    /// The question wraps beside the round badge and is centred on it, however many lines it takes.
    @Test func theQuestionSitsBesideTheBadge() {
        let one = PopoverSpec.badgeRow(top: PopoverSpec.inset, textHeight: 16)
        #expect(one.badge == CGRect(x: 12, y: 12, width: 30, height: 30))
        #expect(one.text.minX == 52 && one.text.maxX == 224)
        #expect(one.text.midY == one.badge.midY)
        #expect(one.height == 30)
        // Two lines taller than the badge: the row grows and the badge stays centred on the text.
        let two = PopoverSpec.badgeRow(top: 12, textHeight: 34)
        #expect(two.height == 34 && two.text.minY == 12 && two.badge.midY == two.text.midY)
        #expect(PopoverSpec.textWidthBesideBadge == 172)
    }

    /// Hover lifts a button's fill by 4 %, a press by 8 %, on every popover button.
    @Test func buttonsAnswerHoverAndPress() {
        #expect(PopoverSpec.fill(0.07, hovering: false, pressed: false) == 0.07)
        #expect(abs(PopoverSpec.fill(0.07, hovering: true, pressed: false) - 0.11) < 1e-9)
        #expect(abs(PopoverSpec.fill(0.07, hovering: true, pressed: true) - 0.15) < 1e-9)
        // Return's button is the one accent: Arc's dialog blue, the same in Light and Dark.
        #expect(PopoverSpec.accent == DialogPalette.dark.accentFill && PopoverSpec.accent == DialogPalette.light.accentFill)
    }

    /// Reader's segments run the full width, equal cells in a 32 pt track, with no ragged right edge.
    @Test func segmentsFillTheWidth() {
        for count in 2...4 {
            let cells = PopoverSpec.segments(count)
            #expect(cells.count == count)
            #expect(cells.first?.minX == PopoverSpec.segmentPadding)
            #expect(cells.last?.maxX == PopoverSpec.contentWidth - PopoverSpec.segmentPadding)
            for c in cells { #expect(c.height == PopoverSpec.segmentHeight - 2 * PopoverSpec.segmentPadding && c.minY == PopoverSpec.segmentPadding) }
            for (a, b) in zip(cells, cells.dropFirst()) { #expect(a.maxX == b.minX && abs(a.width - b.width) <= 1) }
        }
        #expect(PopoverSpec.segmentHeight == 32 && PopoverSpec.segmentRadius == 8)
        #expect(PopoverSpec.knobRadius == 6)
    }

    /// The page's themes are swatches; the chosen one is ringed in the accent, 2 pt out.
    @Test func swatchesRingTheChosenOne() {
        let dots = PopoverSpec.swatches(4)
        #expect(dots.count == 4 && dots[0].minX == 0 && dots[0].minY == PopoverSpec.ringGap + PopoverSpec.ringWidth)
        #expect(dots.allSatisfy { $0.width == PopoverSpec.swatch && $0.height == PopoverSpec.swatch })
        #expect(dots[1].minX - dots[0].maxX == PopoverSpec.swatchGap)
        let ring = PopoverSpec.ring(around: dots[2])
        #expect(ring == dots[2].insetBy(dx: -4, dy: -4))
        #expect(PopoverSpec.ringRadius == ring.width / 2)
        #expect(PopoverSpec.swatchRowHeight == PopoverSpec.swatch + 2 * (PopoverSpec.ringGap + PopoverSpec.ringWidth))
    }
}

/// Notify Me asks one question: a bell, "Tell me when this page changes", what to look for, how often (UI audit C3).
struct NotifyMePopoverCopyTests {
    @Test func oneQuestionAndAFieldThatSaysAnyChange() {
        #expect(NotifyMePopoverCopy.question == "Tell me when this page changes")
        #expect(NotifyMePopoverCopy.placeholder == "Any change")
        #expect(NotifyMePopoverCopy.frequency(.daily) == "Every Day")
        #expect(NotifyMePopoverCopy.frequency(.hourly) == "Every Hour")
        #expect(NotifyMePopoverCopy.confirm(watching: false) == "Notify Me")
        #expect(NotifyMePopoverCopy.confirm(watching: true) == "Done")
    }
}

/// A card over the page (the find bar and Ask on Page's card, 5-Second Previews' card) is drawn one way (UI audit C3).
struct OverPageCardTests {
    @Test func twelvePointCornersAndATenPercentHairline() {
        #expect(OverPageCard.radius == 12)
        #expect(OverPageCard.hairline == 1 && OverPageCard.hairlineAlpha == 0.1)
    }
}
