#!/usr/bin/env python3
"""Settings search's index (Discussion #1089): every row, section, switch and button the Settings panes name,
with the tab it is on, read from the panes' Swift and written to OpenBrowserCore's SettingsIndex+Entries.swift.

    scripts/settings-index.py           write the index
    scripts/settings-index.py --check   fail if the index is out of date (scripts/test.sh runs this)

A row's title and detail are the string literals a SettingsKit row is made with; a `\\(…)` in them becomes its
fallback when it has one (a shortcut's default: `?? "⌘L"`), else "…".
Buttons, switches and pickers outside the kit rows count by their label, under the section they are in.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "Packages/OpenBrowserCore/Sources/OpenBrowserCore/SettingsIndex+Entries.swift")

# The files each tab's rows are written in, in SettingsTab's order, and for a tab with pages each page's
# (SettingsPage's order, as "tab/page").
FILES = [
    ("sync", ["Sources/OpenBrowser/UI/Settings/MemberCardView.swift", "Sources/OpenBrowser/UI/Settings/SyncSection.swift"]),
    ("general/basics", [("Sources/OpenBrowser/UI/Settings/GeneralPage.swift", "", "struct GeneralPage")]),
    ("general/startup", [("Sources/OpenBrowser/UI/Settings/GeneralPage.swift", "", "struct StartupPage")]),
    ("profiles", ["Sources/OpenBrowser/UI/Settings/ProfilesPane.swift"]),
    ("design/addressBar", [("Sources/OpenBrowser/UI/Settings/DesignPages.swift", "", "struct DesignAddressBarPage")]),
    ("design/sidebar", [("Sources/OpenBrowser/UI/Settings/DesignPages.swift", "", "struct DesignSidebarPage")]),
    ("design/pages", [("Sources/OpenBrowser/UI/Settings/DesignPages.swift", "", "struct DesignPagesPage")]),
    ("design/appIcon", ["Sources/OpenBrowser/UI/Settings/AppIconPicker.swift"]),
    ("design/commandBar", [("Sources/OpenBrowser/UI/Settings/DesignPages.swift", "", "struct DesignCommandBarPage")]),
    ("tabs/previews", [("Sources/OpenBrowser/UI/Settings/TabsLinksPages.swift", "", "struct PreviewsPage")]),
    ("tabs/behavior", [("Sources/OpenBrowser/UI/Settings/TabsLinksPages.swift", "", "struct BehaviorPage"),
                       "Sources/OpenBrowser/UI/Settings/AirTrafficControlView.swift"]),
    ("tabs/newTabs", [("Sources/OpenBrowser/UI/Settings/TabsLinksPages.swift", "", "struct NewTabsPage")]),
    ("tabs/views", [("Sources/OpenBrowser/UI/Settings/LinksPane.swift", "", "struct LinksPane")]),
    ("tabs/splitView", [("Sources/OpenBrowser/UI/Settings/LinksPane.swift", "", "struct SplitViewPage")]),
    ("tabs/containers", ["Sources/OpenBrowser/UI/Settings/ContainersPage.swift"]),
    ("ai/max", ["Sources/OpenBrowser/UI/Settings/MaxPane.swift"]),
    ("ai/agents", ["Sources/OpenBrowser/UI/Settings/AgentsPane.swift", ("Sources/OpenBrowser/UI/Settings/AnsweredAgentRow.swift", "Agents that asked"), ("Sources/OpenBrowser/UI/Settings/MCPAgentTiles.swift", "Connect an agent"), ("Sources/OpenBrowser/UI/Settings/CommandLineRow.swift", "Command line")]),
    ("shortcuts", ["Sources/OpenBrowser/UI/Settings/ShortcutsPane.swift"]),
    ("system/about", [("Sources/OpenBrowser/UI/Settings/SystemPages.swift", "", "struct SystemAboutPage")]),
    ("system/environment", [("Sources/OpenBrowser/UI/Settings/SystemPages.swift", "", "struct SystemEnvironmentPage"), "Sources/OpenBrowser/UI/Settings/KeepActiveSitesView.swift"]),
    ("system/reports", ["Sources/OpenBrowser/Perf/PerformancePane.swift"]),
    ("privacy", ["Sources/OpenBrowser/UI/Settings/PrivacyPane.swift", "Sources/OpenBrowser/UI/Settings/DNSProviderMenu.swift",
                 "Sources/OpenBrowser/UI/Settings/FilterListGroupCard.swift"]),
    ("extensions", ["Sources/OpenBrowser/UI/Settings/ExtensionsPane.swift", "Sources/OpenBrowser/UI/Settings/PluginsPane.swift"]),
]

# A Swift string literal. A spliced value `\\(…)` is read whole, string literals inside it and one level of parentheses
# included: `\\(KeyBindingRegistry.shared.action("editURL")?.primary?.display ?? "⌘L")` ended the literal at its first
# inner quote, and Settings search showed the Swift.
SPLICE = r'\\\((?:[^()"\n]|"[^"\\\n]*"|\((?:[^()"\n]|"[^"\\\n]*")*\))*\)'
LIT = r'"((?:' + SPLICE + r'|[^"\\\n]|\\.)*)"'
# A literal may be wrapped for translation (L10n.tr("…"), Discussion #240): the index keeps the English.
TR = r"(?:L10n\.tr\(\s*)?"
# Rows that carry a title (and often a detail) and mark themselves for a search (SettingsSearchTarget).
ROW = re.compile(r"\bSettings(?:SwitchRow|ToggleRow|PlainRow|FeatureRow|SwitchLine|TileRow)\(\s*(?:" + TR + LIT + r"|(\w+\.settingsTitle)\b)")
HEADER = re.compile(r"\bSettingsHeader\(\s*" + TR + LIT)
# A row with no title of its own to read (a line in a card) names itself for search: .settingsSearchTarget("…").
TARGET = re.compile(r"\.settingsSearchTarget\(\s*" + TR + LIT)
LABEL = re.compile(r"\b(?:Button|Toggle|Picker)\(\s*" + TR + LIT)
DETAIL = re.compile(r"\bdetail:\s*(?:Text\(\s*)?" + TR + r"(" + LIT + r"(?:\s*\+\s*" + LIT + r")*)")
# Labels too plain to find anything by.
PLAIN = {"done", "remove", "remove…", "forget", "cancel", "ok", "add", "edit", "clear", "close", "delete", "reset", "save"}
# Words a row is also found by, though Settings doesn't show them (SettingsEntry.keywords), by the row's title.
# "Dia" is on each row that brings Dia's look or behavior, itself or in one of its choices, and on each that works only
# for such a row, so a search for "Dia" lists them all, wherever they sit, and nobody who doesn't search sees anything
# new. A row that only took the name of a setting Dia has, for what every browser does (haptics, ad blocking, usage
# stats), doesn't get it.
KEYWORDS = {
    "New tab opens": "Dia",
    "Tab card on hover": "Dia",
    "Colorful favorite outline": "Dia",
    "Open folders on cards": "Dia",
    "Site icons on folders": "Dia",
    "More folder icons": "Dia",
    "Group links you ⌘-click": "Dia",
    "⌥⇧-click opens tab in group": "Dia",
    "Tidy Group Names": "Dia",
    "Add emoji to new tab groups": "Dia",
    "Add color to new tab groups": "Dia",
    "Glow on the page an agent controls": "Dia",
    "Mark in the sidebar": "Dia",
    "Show the side panel’s name above its page": "Dia",
}


def spliced(m: re.Match) -> str:
    """A spliced value: its fallback when it has one (a shortcut's default, `?? "⌘L"`), else "…"."""
    fallback = re.search(r'\?\?\s*"([^"\\\n]*)"\s*\)$', m.group(0))
    return fallback.group(1) if fallback else "…"


def text(literal: str) -> str:
    s = re.sub(SPLICE, spliced, literal)
    s = s.replace('\\"', '"').replace("\\n", " ").replace("\\\\", "\\")
    return re.sub(r"\s+", " ", s).strip()


def joined(literals: str) -> str:
    return text("".join(re.findall(LIT, literals)))


def entries():
    seen = set()
    out = []
    for tab, files in FILES:
        for item in files:
            if isinstance(item, tuple):
                path, section, *only = item
            else:
                path, section, only = item, "", []
            src = open(os.path.join(ROOT, path), encoding="utf-8").read()
            if only:
                # One view of a file with several: from its declaration to the next top-level declaration.
                start = src.index(only[0])
                nxt = re.search(r"\n(?:private |fileprivate )?(?:struct|enum|extension|final class|class) ", src[start + 1:])
                src = src[start:start + 1 + nxt.start()] if nxt else src[start:]
            marks = []
            for m in HEADER.finditer(src):
                marks.append((m.start(), "header", text(m.group(1)), m.end()))
            for pattern in (ROW, TARGET):
                for m in pattern.finditer(src):
                    marks.append((m.start(), "row", text(m.group(1)) if m.group(1) is not None else m.group(2), m.end()))
            for m in LABEL.finditer(src):
                marks.append((m.start(), "label", text(m.group(1)), m.end()))
            marks.sort()
            for i, (start, kind, title, end) in enumerate(marks):
                if not title or "…" == title:
                    continue
                if kind == "header":
                    section = title
                    key = (tab, title, "")
                    if key not in seen:
                        seen.add(key)
                        out.append((tab, "", title, "", True))
                    continue
                if kind == "label" and title.lower() in PLAIN:
                    continue
                detail = ""
                if kind == "row":
                    stop = marks[i + 1][0] if i + 1 < len(marks) else len(src)
                    d = DETAIL.search(src, end, min(stop, end + 1200))
                    if d:
                        detail = joined(d.group(1))
                key = (tab, title, section)
                if key in seen:
                    continue
                seen.add(key)
                # A kit row marks itself; a plain button or switch is found through its section's header.
                out.append((tab, section, title, detail, kind == "row"))
    return out


def swift(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def render(rows) -> str:
    lines = [
        "// Generated by scripts/settings-index.py from the Settings panes (Discussion #1089). Don't edit by hand:",
        "// change the panes and run the script; scripts/test.sh fails when this is out of date.",
        "",
        "extension SettingsIndex {",
        "    public static let entries: [SettingsEntry] = [",
    ]
    for place, section, title, detail, marked in rows:
        tab, _, page = place.partition("/")
        where = f"tab: .{tab}, page: .{page}" if page else f"tab: .{tab}"
        keywords = f", keywords: {swift(KEYWORDS[title])}" if title in KEYWORDS else ""
        # Keep references to named Swift titles so the index follows their definitions.
        title = title if re.fullmatch(r"\w+\.settingsTitle", title) else swift(title)
        lines.append(f"        SettingsEntry({where}, section: {swift(section)}, title: {title}, "
                     f"detail: {swift(detail)}, marked: {'true' if marked else 'false'}{keywords}),")
    lines += ["    ]", "}", ""]
    return "\n".join(lines)


def check_tabs():
    src = open(os.path.join(ROOT, "Packages/OpenBrowserCore/Sources/OpenBrowserCore/SettingsTab.swift"), encoding="utf-8").read()
    cases = re.search(r"\bcase (sync[^\n]*)", src).group(1)
    tabs = [c.strip() for c in cases.split(",")]
    page_enum = src[src.index("public enum SettingsPage"):]
    page_enum = page_enum[:page_enum.index("public var id")]
    pages = [c.strip() for line in re.findall(r"^\s*case ([^\n]*)", page_enum, re.M) for c in line.split(",")]
    tab_of = {}
    body = src[src.index("public var tab: SettingsTab {"):]
    for names, tab in re.findall(r"case ([.\w, ]+): return \.(\w+)", body[:body.index("public var title")]):
        for n in names.split(","):
            tab_of[n.strip().lstrip(".")] = tab
    want = []
    for t in tabs:
        mine = [p for p in pages if tab_of.get(p) == t]
        want += [f"{t}/{p}" for p in mine] if mine else [t]
    known = [t for t, _ in FILES]
    if want != known:
        print(f"settings-index: Settings' tabs and pages are {want}, the index knows {known}; add the new one's files to FILES")
        sys.exit(1)


def main():
    check_tabs()
    rows = entries()
    gone = sorted(set(KEYWORDS) - {title for _, _, title, _, _ in rows})
    if gone:
        print(f"settings-index: KEYWORDS names rows no pane has: {', '.join(gone)}; use the row's new title, "
              "or take it out")
        sys.exit(1)
    new = render(rows)
    if "--check" in sys.argv:
        old = open(OUT, encoding="utf-8").read() if os.path.exists(OUT) else ""
        if old != new:
            print("settings-index: Packages/OpenBrowserCore/Sources/OpenBrowserCore/SettingsIndex+Entries.swift is out of date; "
                  "run scripts/settings-index.py")
            sys.exit(1)
        print(f"settings-index: up to date ({new.count('SettingsEntry(')} entries)")
        return
    with open(OUT, "w", encoding="utf-8") as f:
        f.write(new)
    print(f"settings-index: wrote {new.count('SettingsEntry(')} entries")


if __name__ == "__main__":
    main()
