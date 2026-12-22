#!/usr/bin/env python3
"""scripts/lint.py's local-type-in-long-function: a type declared inside a long function body is found (the compiler
then type-checks the whole body on every build), and string braces or short functions don't confuse it. And
debug-url-part-not-called: every part of openbrowser://debug's case is called, in order. And observable-long-body: an
@Observable class keeps its body short. And ui-ascii-ellipsis: a string says "…", not three periods, unless Arc's does."""
from functools import lru_cache
import importlib.util
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("lint", ROOT / "scripts/lint.py")
lint = importlib.util.module_from_spec(spec)
spec.loader.exec_module(lint)

findings = lru_cache(maxsize=1)(lint.findings)


def violations(rule, *, allow_baseline=False):
    counts, where = findings()
    baseline = lint.load_baseline() if allow_baseline else {}
    return {key: where[key] for key, count in counts.items() if key[0] == rule and count > baseline.get(key, 0)}


def colour_spellings(line):
    return [text for rule, _, text in lint.copy_findings([line]) if rule == "ui-colour-spelling"]


def function(body_lines, local=None, name="handle"):
    lines = [f"    func {name}(_ u: URL) {{"]
    lines += [f"        let x{i} = \"{{ not a brace }}\" // }}" for i in range(body_lines)]
    if local:
        lines.insert(len(lines) // 2, f"        {local}")
    return lines + ["    }"]


class LocalTypeTests(unittest.TestCase):
    def test_a_local_typealias_in_a_long_function_is_found(self):
        found = lint.long_functions_with_local_types(["final class A {"] + function(300, "typealias Key = B.Key") + ["}"])
        self.assertEqual([start for start, _ in found], [2])

    def test_every_kind_of_local_type(self):
        for local in ("struct S {}", "final class C {}", "enum E { case a }", "private struct P {}", "protocol Q {}"):
            self.assertTrue(lint.long_functions_with_local_types(function(250, local)), local)

    def test_a_short_function_or_one_without_a_type_is_fine(self):
        self.assertEqual(lint.long_functions_with_local_types(function(50, "typealias Key = B.Key")), [])
        self.assertEqual(lint.long_functions_with_local_types(function(500)), [])

    def test_the_function_ends_where_its_braces_do(self):
        # Two functions: the long one has no local type, the short one after it does. Neither is found.
        lines = function(300) + function(10, "struct S {}", name="other")
        self.assertEqual(lint.long_functions_with_local_types(lines), [])

    def test_multiline_strings_hide_their_braces(self):
        lines = ["    func f() {", '        let js = """', "        }}}} {", '        """'] + ["        _ = 1"] * 250 + \
                ["        typealias K = Int", "    }"]
        self.assertEqual([start for start, _ in lint.long_functions_with_local_types(lines)], [1])

    def test_the_app_has_none(self):
        self.assertEqual(violations("local-type-in-long-function"), {},
                         "a long function declares a type inside it (scripts/lint.py local-type-in-long-function)")


def part(n):
    return f"extension AppDelegate {{\n    func debugURL{n}(_ u: URL, _ dict: [String: String]) -> Bool {{\n        return false\n    }}\n}}\n"


class DebugURLPartTests(unittest.TestCase):
    def test_every_part_called_in_order_is_fine(self):
        app = "        case \"debug\":\n            if debugURL1(u, dict) || debugURL2(u, dict) || debugURL3(u, dict) { return }\n"
        self.assertEqual(lint.debug_url_parts_not_called({f"p{n}": part(n) for n in (1, 2, 3)}, app), [])

    def test_a_part_the_case_forgets_is_found(self):
        app = "            if debugURL1(u, dict) || debugURL2(u, dict) { return }\n"
        self.assertEqual(lint.debug_url_parts_not_called({f"p{n}": part(n) for n in (1, 2, 3)}, app), ["debugURL3"])

    def test_parts_out_of_order_are_found(self):
        app = "            if debugURL2(u, dict) || debugURL1(u, dict) { return }\n"
        self.assertEqual(lint.debug_url_parts_not_called({f"p{n}": part(n) for n in (1, 2)}, app), ["debugURL1", "debugURL2"])

    def test_the_app_calls_every_part(self):
        self.assertEqual(violations("debug-url-part-not-called"), {},
                         "a openbrowser://debug part isn't called (scripts/lint.py debug-url-part-not-called)")




def observable(body_lines, attribute="@Observable"):
    return [attribute, "final class Store {"] + [f"    var x{i} = 0" for i in range(body_lines)] + ["}"]


class ObservableBodyTests(unittest.TestCase):
    def test_a_long_observable_body_is_found(self):
        self.assertEqual([start for start, _ in lint.observable_long_bodies(observable(400))], [2])
        self.assertTrue(lint.observable_long_bodies(observable(400, "@MainActor @Observable")))
        self.assertTrue(lint.observable_long_bodies(["@MainActor", "@Observable"] + observable(400)[1:]))

    def test_a_short_body_or_a_plain_class_is_fine(self):
        self.assertEqual(lint.observable_long_bodies(observable(100)), [])
        self.assertEqual(lint.observable_long_bodies(observable(400, "@MainActor")), [])

    def test_the_body_ends_at_its_brace_and_extensions_dont_count(self):
        lines = observable(50) + ["", "extension Store {"] + [f"    func f{i}() {{}}" for i in range(500)] + ["}"]
        self.assertEqual(lint.observable_long_bodies(lines), [])

    def test_the_app_has_none(self):
        self.assertEqual(violations("observable-long-body"), {},
                         "an @Observable class has a long body (scripts/lint.py observable-long-body)")

class UIColourSpellingTests(unittest.TestCase):
    def test_interpolated_code_is_skipped_and_visible_words_are_checked(self):
        self.assertEqual(colour_spellings(r'Text("Use \(choice("Colour"))")'), [])
        self.assertEqual(colour_spellings(r'Text("Set \(name) colour")'), ["Set  colour"])

    def test_words_the_app_shows_are_found(self):
        self.assertEqual(colour_spellings('                .help("Colour")\n'), ["Colour"])
        self.assertEqual(colour_spellings('        SettingsSwitchRow("Player in the space’s colour",\n'), ["Player in the space’s colour"])
        self.assertEqual(colour_spellings('        Text("Shown in full colour when the space is open.")\n'), ["Shown in full colour when the space is open."])

    def test_readouts_keys_comments_and_us_spelling_are_not(self):
        for line in ('        .help("Color")\n',
                     '        OpenBrowserLog.note("OpenBrowser page colours \\(label): \\($0)")\n',
                     '        "toolbar colour \\(label): bar=\\(bar)"\n',
                     '        if let label = dict["floatingSidebarColour"] {\n',
                     '        // the swatch said "Colour" here\n',
                     '        .help("Color") // not "Colour"\n'):
            self.assertEqual(colour_spellings(line), [], line)

    def test_new_ones_fail_the_lint(self):
        self.assertEqual(violations("ui-colour-spelling", allow_baseline=True), {},
                         'the app spells "colour" where it writes "color" (scripts/lint.py ui-colour-spelling)')


class WaitUntilExitTests(unittest.TestCase):
    def test_the_app_and_openbrowsercore_have_none(self):
        self.assertEqual(violations("wait-until-exit"), {},
                         "Process.waitUntilExit() returns 70 ms late: use OpenBrowserCore's ProcessExit")

    def test_a_call_is_found_and_a_comment_is_not(self):
        self.assertTrue(lint.waits_until_exit("        process.waitUntilExit()\n"))
        self.assertTrue(lint.waits_until_exit("        try p.run(); p.waitUntilExit()\n"))
        self.assertFalse(lint.waits_until_exit("        exit.wait()  // not process.waitUntilExit(), 70 ms late\n"))

class NoescapeBlockInCTypeTests(unittest.TestCase):
    def test_the_app_has_none(self):
        self.assertEqual(violations("noescape-block-in-c-type"), {},
                         "a @convention(c) type takes a block that isn't @escaping (noescape-block-in-c-type)")

    def test_a_block_without_escaping_is_found(self):
        self.assertTrue(lint.noescape_block_in_c_type(
            "typealias E = @convention(c) (AnyObject, Selector, NSString, @convention(block) (Any?, Error?) -> Void) -> Void\n"))
        self.assertFalse(lint.noescape_block_in_c_type(
            "typealias E = @convention(c) (AnyObject, Selector, NSString, @escaping @convention(block) (Any?, Error?) -> Void) -> Void\n"))
        self.assertFalse(lint.noescape_block_in_c_type("let b: @convention(block) () -> Void = {}\n"))
        self.assertFalse(lint.noescape_block_in_c_type("// @convention(c) (@convention(block) () -> Void) -> Void\n"))

class BehindWindowBlurTests(unittest.TestCase):
    # promise: #2276
    def test_a_blur_of_the_desktop_is_found(self):
        found = lambda line: bool(lint.BEHIND_WINDOW.search(lint.code(line)))
        self.assertTrue(found("        blur.blendingMode = .behindWindow\n"))
        self.assertTrue(found("        guard let c = ShellView.makeBehindWindowCapture() else { return }\n"))
        self.assertFalse(found("    static func makeBehindWindowCapture() -> CALayer? {\n"))
        self.assertFalse(found("        blur.blendingMode = OverlayGround.material(drawnInWindow: inWindow).blending\n"))
        self.assertFalse(found("        blur.blendingMode = .withinWindow  // not .behindWindow: that is the desktop\n"))

class LegacyNotificationsInAppTests(unittest.TestCase):
    def test_the_app_has_none(self):
        self.assertEqual(violations("legacy-notifications-in-app"), {},
                         "NSUserNotificationCenter in OpenBrowser's process: macOS refuses it once OpenBrowser is a modern client (#1310)")

    def test_the_types_are_found_and_comments_are_not(self):
        found = lambda line: bool(lint.LEGACY_NOTIFICATIONS.search(lint.code(line)))
        self.assertTrue(found("    let note = NSUserNotification()\n"))
        self.assertTrue(found("    NSUserNotificationCenter.default.deliver(note)\n"))
        self.assertTrue(found("final class R: NSObject, NSUserNotificationCenterDelegate {\n"))
        self.assertFalse(found("    let center = UNUserNotificationCenter.current()  // not NSUserNotificationCenter (#1310)\n"))
        self.assertFalse(found("@preconcurrency import UserNotifications\n"))


class UIAsciiEllipsisTests(unittest.TestCase):
    def found(self, *lines):
        return [text for rule, _, text in lint.copy_findings(lines) if rule == "ui-ascii-ellipsis"]

    def test_three_periods_after_a_word_are_found(self):
        self.assertEqual(self.found('        field.placeholderString = "Search Spaces..."'), ["Search Spaces..."])
        self.assertEqual(self.found('            Text("Summarizing for you...")'), ["Summarizing for you..."])
        self.assertEqual(self.found('        item.title = "Move \\(name) to Space..."'), ["Move  to Space..."])

    def test_the_ellipsis_character_and_code_are_not(self):
        self.assertEqual(self.found(
            '        field.placeholderString = "Search Spaces…"',
            '        SettingsPointsSlider("Glass opacity", range: 0...100)',
            '        let js = "document.adoptedStyleSheets=[...document.adoptedStyleSheets,s];"',
            '        lines.append("- ... and \\(conflicts.count - 8) more")',
            '        let label = "\\(text[start...])"',
            '        // the field said "Search Spaces..." before',
            '        name.placeholderString = "Space name…" // not "Space name..."',
        ), [])

    def test_a_multiline_string_is_skipped(self):
        self.assertEqual(self.found('    let help = """', '        openbrowser --session research <tool> ...', '        Loading...',
                                    '        """', '    let title = "Loading..."'), ["Loading..."])

    def test_arcs_own_strings_keep_their_periods(self):
        self.assertEqual(self.found('    public static let placeholder = "Find in page..."',
                                    '    public static let placeholder = "Search..."',
                                    '        Row(.save, "Save..."), Row(.message, "Send via iMessage...")'), [])

    def test_the_apps_have_none(self):
        self.assertEqual(violations("ui-ascii-ellipsis"), {},
                         'a string says "..." where it means "…" (scripts/lint.py ui-ascii-ellipsis)')


def settings_card(rows, header=None, kind="SettingsFeatureCard", between=()):
    lines = ["        SettingsCardPane {"]
    if header:
        lines.append(f'            SettingsHeader("{header}").padding(.top, 20)')
    lines += list(between)
    lines.append(f"            {kind} {{")
    for i in range(rows):
        if i:
            lines.append("                SettingsCardDivider()")
        lines.append(f'                SettingsToggleRow("Row {i} {{not a brace}}", detail: "", isOn: $on)')
    return lines + ["            }", "        }"]


class SettingsCardWithoutHeaderTests(unittest.TestCase):
    """UI/UX audit S3: Tabs & Links ▸ Behavior opened on one card of twelve switches with no header."""

    def test_a_long_card_without_a_header_is_found(self):
        self.assertEqual(lint.settings_cards_without_header(settings_card(7)), [(2, 7)])
        self.assertEqual(lint.settings_cards_without_header(settings_card(12, kind="SettingsCard")), [(2, 12)])

    def test_a_header_or_six_rows_is_fine(self):
        self.assertEqual(lint.settings_cards_without_header(settings_card(12, header="Pinned tabs")), [])
        self.assertEqual(lint.settings_cards_without_header(settings_card(6)), [])

    def test_comments_between_the_header_and_its_card_are_fine(self):
        lines = settings_card(8, header="Switching", between=["            // Not in Arc (#1526).", ""])
        self.assertEqual(lint.settings_cards_without_header(lines), [])

    def test_rows_behind_a_gate_count_and_the_card_ends_at_its_brace(self):
        gated = ["            SettingsCard {", '                SettingsToggleRow("A", detail: "", isOn: $a)']
        gated += ["                if gate {", "                    SettingsCardDivider()",
                  '                    SettingsToggleRow("B", detail: "", isOn: $b)', "                }"] * 6
        gated += ["            }", "            SettingsCardDivider()", "            SettingsCardDivider()"]
        self.assertEqual(lint.settings_cards_without_header(gated), [(1, 7)])

    def test_the_app_has_none_past_the_baseline(self):
        self.assertEqual(violations("settings-card-without-header", allow_baseline=True), {},
                         "a Settings card has more than 6 rows and no header (scripts/lint.py settings-card-without-header)")


class SystemTooltipTests(unittest.TestCase):
    """One hover tip in the browser window (UI audit C4): ArcTooltip, not AppKit's toolTip or SwiftUI's .help."""

    def test_appkit_and_swiftui_tips_are_found(self):
        found = lambda line, rel="UI/Reader/ReaderOverlayView.swift": lint.system_tooltip(rel, line)
        self.assertTrue(found("        toolTip = help\n"))
        self.assertTrue(found("        remove.toolTip = \"Hide\"\n"))
        self.assertTrue(found("            if toolTip != tip { toolTip = tip }\n"))
        self.assertTrue(found("            .buttonStyle(.plain).help(\"Done\").clickTarget(\"Boost Done\")\n"))
        self.assertTrue(found("                .help(\"Remove Icon\")\n"))

    def test_reads_clearing_methods_settings_and_said_exceptions_are_not(self):
        found = lambda line, rel="UI/Home/HomeKit.swift": lint.system_tooltip(rel, line)
        self.assertFalse(found("        toolTip = nil\n"))
        self.assertFalse(found("        if toolTip != tip {\n"))
        self.assertFalse(found("                row.setAccessibilityHelp(row.toolTip)\n"))
        self.assertFalse(found("        let text = engineRow.help(site: siteName)\n"))
        self.assertFalse(found("            b.setSymbol(call.symbol(which), iconSize: size, help: call.help(which))\n"))
        self.assertFalse(found("        // toolTip = \"old\"\n"))
        self.assertFalse(found("            .help(\"Let it ask again\")\n", rel="UI/Settings/LinkHandlersView.swift"))
        self.assertFalse(found("        item.toolTip = value.toolTip  // keeps AppKit's tooltip: a menu item\n"))

    def test_the_browser_window_has_none_past_the_baseline(self):
        # Two lines are left for the PRs that rewrite them (the Reader's Aa popover, #31; the find bar's count, #23).
        self.assertEqual(violations("system-tooltip", allow_baseline=True), {},
                         "an AppKit toolTip or SwiftUI .help in the browser window: use arcHelp or .arcTooltip")
        allowed = {rel for rule, rel in lint.load_baseline() if rule == "system-tooltip"}
        self.assertLessEqual(allowed, {"UI/Reader/ReaderOverlayView.swift", "UI/AskOnPageCard.swift"})


class WidgetWithoutOpenBrowserCoreTests(unittest.TestCase):
    # promise: #2063
    def test_the_widget_takes_in_no_openbrowsercore(self):
        found, where = findings()
        hits = {k: where[k] for k in found if k[0] == "widget-without-openbrowsercore"}
        self.assertEqual(hits, {}, "the iPhone widget imports or links OpenBrowserCore: 20 MB in an extension with a 30 MB budget (#2063)")

    def test_an_import_or_a_package_link_is_found(self):
        target = ("\t\tC0A0000000000000000000A4 /* OpenBrowserWidgets */ = {\n\t\t\tisa = PBXNativeTarget;\n"
                  "\t\t\tname = OpenBrowserWidgets;\n\t\t\tpackageProductDependencies = (\n"
                  "\t\t\t\tC0A0000000000000000000C2 /* OpenBrowserCore */,\n\t\t\t);\n\t\t};\n")
        app = ("\t\tC0A000000000000000000010 /* OpenBrowser */ = {\n\t\t\tisa = PBXNativeTarget;\n"
               "\t\t\tpackageProductDependencies = (\n\t\t\t\tC0A000000000000000000031 /* OpenBrowserCore */,\n\t\t\t);\n\t\t};\n")
        self.assertEqual(len(lint.widget_openbrowsercore_links({}, app + target)), 1)
        self.assertEqual(lint.widget_openbrowsercore_links({}, app), [])
        self.assertEqual(lint.widget_openbrowsercore_links({"w.swift": "import SwiftUI\nimport OpenBrowserCore\n"}, ""), [("w.swift", 2)])
        self.assertEqual(lint.widget_openbrowsercore_links({"w.swift": "// No `import OpenBrowserCore` here (#2063)\n"}, ""), [])


class DesignRuleTests(unittest.TestCase):
    """The design rules (docs/design-system.md): numbers in views and circular corners are found; tokens, circles and
    the miniature drawings are not."""

    def rules(self, line, rel="UI/Sidebar/Row.swift", text=""):
        return sorted(lint.design_findings(rel, line, text))

    def test_raw_numbers_in_a_view_are_found(self):
        self.assertEqual(self.rules(".animation(.easeOut(duration: 0.12), value: hot)"), ["design-raw-duration"])
        self.assertEqual(self.rules("fade.duration = 0.2"), ["design-raw-duration"])
        self.assertEqual(self.rules(".font(.system(size: 12.5, weight: .medium))"), ["design-raw-font-size"])
        self.assertEqual(self.rules("label.font = .systemFont(ofSize: 13)"), ["design-raw-font-size"])
        self.assertEqual(self.rules(".fill(Color.primary.opacity(0.08))"), ["design-raw-ink"])
        self.assertEqual(self.rules("NSColor.black.withAlphaComponent(0.1)"), ["design-raw-ink"])
        self.assertEqual(self.rules("NSColor(white: 1, alpha: 0.11)"), ["design-raw-ink"])
        self.assertEqual(self.rules("RoundedRectangle(cornerRadius: 6, style: .continuous)"), ["design-raw-radius"])

    def test_tokens_zeros_and_computed_values_are_fine(self):
        self.assertEqual(self.rules("RoundedRectangle(cornerRadius: Design.Radius.control, style: .continuous)"), [])
        self.assertEqual(self.rules(".animation(.easeOut(duration: Design.Motion.hover), value: hot)"), [])
        self.assertEqual(self.rules("fade.duration = 0"), [])
        self.assertEqual(self.rules("RoundedRectangle(cornerRadius: 0)"), [])
        self.assertEqual(self.rules(".font(.system(size: 13 * scale))"), [])
        self.assertEqual(self.rules(".fill(Color.primary.opacity(hot ? ink.hover : 0))"), [])

    def test_circular_corners_are_found(self):
        self.assertEqual(self.rules("let p = CGPath(roundedRect: r, cornerWidth: 6, cornerHeight: 6, transform: nil)"),
                         ["design-circular-corner"])
        self.assertEqual(self.rules("NSBezierPath(roundedRect: b, xRadius: r, yRadius: r).fill()"), ["design-circular-corner"])
        self.assertEqual(self.rules("layer?.cornerRadius = r", text="layer?.cornerRadius = r"), ["design-circular-corner"])

    def test_continuous_corners_and_circles_are_fine(self):
        self.assertEqual(self.rules("RoundedRectangle(cornerRadius: r, style: .continuous)"), [])
        self.assertEqual(self.rules("RoundedRectangle(cornerRadius: r).fill(x)"), [])  # continuous by default (SDK 27)
        self.assertEqual(self.rules("dot.cornerRadius = d / 2"), [])
        self.assertEqual(self.rules("pill.layer?.cornerRadius = L.pillHeight / 2"), [])
        self.assertEqual(self.rules("card.cornerRadius = r", text="card.cornerRadius = r\ncard.cornerCurve = .continuous"), [])

    def test_reduce_motion_is_read_through_one_switch(self):
        self.assertEqual(self.rules("guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }"),
                         ["reduce-motion-direct-read"])
        self.assertEqual(self.rules("@Environment(\\.accessibilityReduceMotion) private var reduceMotion"), ["reduce-motion-direct-read"])
        self.assertEqual(self.rules("guard !ReduceMotion.isOn else { return }"), [])
        self.assertEqual(self.rules("static var isOn: Bool { forced ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }",
                                    rel="UI/ReduceMotion.swift"), [])

    def test_outside_the_ui_and_in_miniature_drawings_nothing_is_found(self):
        self.assertEqual(self.rules("RoundedRectangle(cornerRadius: 3)", rel="UI/Settings/Pictures/LinksPictures.swift"), [])
        self.assertEqual(self.rules("let timeout = Timer(duration: 0.5)", rel="Services/Wait.swift"), [])

    def test_the_app_adds_none(self):
        found, where = findings()
        base = lint.load_baseline()
        over = {k: where[k] for k, n in found.items() if k[0].startswith(("design-", "reduce-motion-")) and n > base.get(k, 0)}
        self.assertEqual(over, {}, "a view writes a number or a circular corner: take it from OpenBrowserCore's Design tokens")


class WaitBeforeReadoutTests(unittest.TestCase):
    """A scenario polls a readout instead of sleeping before it (Discussion #1641)."""

    def found(self, *lines):
        return lint.waits_before_readouts([line + "\n" for line in lines])

    def test_a_fixed_wait_before_a_readout_is_found(self):
        self.assertEqual(self.found("openbrowser://action/newTab", "wait 1.5", "# the tab", "openbrowser://debug?selectedTab=a", "expect-log selected tab a: x"), [2])
        self.assertEqual(self.found("wait 1", "openbrowser://debug?currentSpace=a&settled=1", "expect-log current space a: Work"), [1])

    def test_a_wait_that_says_why_stays(self):
        self.assertEqual(self.found("wait 3   # nothing may change", "openbrowser://debug?selectedTab=a", "expect-log selected tab a: x"), [])

    def test_a_command_that_does_something_or_that_nothing_reads_is_fine(self):
        self.assertEqual(self.found("wait 1", "openbrowser://debug?selectTab=2", "expect-log selected"), [])
        self.assertEqual(self.found("wait 1", "openbrowser://debug?selectedTab=a&press=1", "expect-log selected"), [])
        self.assertEqual(self.found("wait 1", "openbrowser://debug?selectedTab=a", "wait 1"), [])


if __name__ == "__main__":
    unittest.main()
