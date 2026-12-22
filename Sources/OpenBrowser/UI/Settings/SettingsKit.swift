import AppKit
import SwiftUI

/// Geometry of Arc 1.172.2's Settings window, measured on 11 and 12 Nov 2026 from its window captures and
/// accessibility tree (GitHub #372): 684 × 650 pt, a toolbar of tabs from y 32 to 88, a body of 562 pt under it,
/// cards 556 pt wide with a 64 pt margin.
enum SettingsMetrics {
    /// Arc's 684 × 650, wider by the list down the left of every tab (and its hairline), so the page beside the list is
    /// Arc's width and every pane is laid out as in Arc's window (Pacct's mockups, 11 Dec 2026; SettingsColumns).
    static let pageWidth = CGFloat(SettingsColumns.pageWidth)
    static let pageListWidth = CGFloat(SettingsColumns.listWidth)
    static let windowSize = CGSize(width: SettingsColumns.windowWidth, height: 650)
    /// The tabs sit 32 pt down (under the title bar); the selected one's pill is 47 pt tall and the bar ends,
    /// with its hairline, at y 88.
    static let tabBarTop: CGFloat = 32
    static let tabBarHeight: CGFloat = 56
    static let tabPillHeight: CGFloat = 47
    static let tabMinWidth: CGFloat = 55
    static let tabCorner: CGFloat = 7
    /// The tabs’ symbols: 19 pt, off DesignScale’s steps, kept with the rest of the toolbar measured from Arc (#372).
    static let tabSymbolSize: CGFloat = 19
    /// Cards sit 64 pt from the window's sides, 20 pt below the bar.
    static let paneInset = CGFloat(SettingsColumns.inset)
    static let paneTop: CGFloat = 20
    static let paneBottom: CGFloat = 20
    static let cardCorner: CGFloat = Design.Radius.settingsCard
    static let cardRowInset: CGFloat = 10
    static let pictureWidth: CGFloat = 88
    static let pictureBorder: CGFloat = 3
    static let pictureSpacing: CGFloat = 14
    /// Arc's Max pictures: 5 pt corners on the tile, 8 on the white frame 3 pt round it.
    static let pictureCorner: CGFloat = 5
    static let pictureFrameCorner: CGFloat = pictureCorner + pictureBorder
    /// Arc's Advanced tab's 20 pt coloured tiles: 5 pt corners.
    static let tileCorner: CGFloat = 5
    static let pictureTextInset = pictureWidth + 2 * pictureBorder + pictureSpacing
    static let cardRowHeight: CGFloat = 36
    static let controlHeight: CGFloat = 24
}

/// The tab bar's look for the macOS OpenBrowser runs on (SettingsTabBarLook, #2158). openbrowser://debug?settingsTabLook=27|26|system
/// draws another release's look, so the macOS 27 one can be seen and checked on an older Mac.
@MainActor @Observable
final class SettingsTabLookSetting {
    static let shared = SettingsTabLookSetting()
    var forcedMajor: Int?
    var look: SettingsTabBarLook {
        .forMacOS(major: forcedMajor ?? ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
    }
    /// What the chosen tab drew last: "glass" or "outlined" (the readout's proof the look reached the view).
    @ObservationIgnored var drawn = "-"
}

/// Arc's Settings colours as they read in its window captures (raw Display P3 bytes, dark and light). The
/// window follows the system appearance. Victor (12 Nov 2026): not Arc's navy; the window keeps the
/// system's window colour OpenBrowser's Settings had before, with the cards and hairlines laid over it as before.
enum SettingsPalette {
    private static func p3(_ r: Int, _ g: Int, _ b: Int) -> NSColor {
        NSColor(displayP3Red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
    }
    private static func dynamic(dark: NSColor, light: NSColor) -> NSColor {
        NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light }
    }
    private static func white(_ a: CGFloat) -> NSColor { NSColor.white.withAlphaComponent(a) }
    private static func black(_ a: CGFloat) -> NSColor { NSColor.black.withAlphaComponent(a) }

    static let window = NSColor.windowBackgroundColor
    /// The hairline under the tabs.
    static let tabLine = dynamic(dark: white(0.08), light: black(0.08))
    static let card = dynamic(dark: white(0.05), light: white(0.6))
    /// Card border and the hairlines between rows.
    static let hairline = dynamic(dark: white(0.1), light: black(0.1))
    static let selectedTab = dynamic(dark: white(0.1), light: p3(255, 255, 255))
    static let selectedTabBorder = dynamic(dark: white(0.12), light: p3(255, 255, 255))
    /// A chosen row of a list (the profiles).
    static let selectedRow = dynamic(dark: white(0.1), light: black(0.06))
}

extension Color {
    /// The system's accent colour (a chosen tab, a chosen choice), as Arc's Settings and every macOS app show it (#1772).
    static let settingsAccent = Color(nsColor: .controlAccentColor)
    static let settingsWindow = Color(nsColor: SettingsPalette.window)
    static let settingsHairline = Color(nsColor: SettingsPalette.hairline)
}

/// The macOS switch, small, in the system's accent colour, as Arc 1.17x's Settings use (#1772). OpenBrowser drew its own 36 × 16 pt
/// capsule in a fixed blue, so the accent chosen in System Settings never showed.
extension View {
    func settingsSwitch() -> some View { toggleStyle(.switch).controlSize(.small) }
}

private extension View {
    /// Arc's card: a 1 pt hairline round a slightly lighter fill, 5.5 pt corners.
    func settingsCardLook() -> some View {
        frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: SettingsMetrics.cardCorner, style: .continuous).fill(Color(nsColor: SettingsPalette.card)))
            .overlay(RoundedRectangle(cornerRadius: SettingsMetrics.cardCorner, style: .continuous)
                .strokeBorder(Color.settingsHairline, lineWidth: 1))
    }
}

/// Rounded card behind grouped rows.
struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var id = UUID()
    var body: some View { VStack(spacing: 0) { content }.settingsCardLook().environment(\.settingsCardID, id) }
}

/// One card row: label on the left, control on the right, 36 pt tall.
struct SettingsCardRow<Leading: View, Trailing: View>: View {
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            leading
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, SettingsMetrics.cardRowInset)
        .padding(.vertical, 10)
        .frame(minHeight: SettingsMetrics.cardRowHeight)
        .settingsRowLayout(nil, pictured: false)
    }
}

/// Hairline between card rows, inset 10 like Arc's.
struct SettingsCardDivider: View {
    var body: some View {
        Rectangle().fill(Color.settingsHairline)
            .frame(height: 1)
            .padding(.horizontal, SettingsMetrics.cardRowInset)
    }
}

/// 11 pt secondary title above a card ("Your Data and Settings" in Arc's Profiles). The kit's rows hold their English
/// (Settings search and the layout probes read it) and show it in OpenBrowser's language (`L10n.lookup`, #240).
struct SettingsHeader: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: DesignScale.Text.caption)).foregroundStyle(.secondary)
            .padding(.leading, SettingsMetrics.cardRowInset)
            .padding(.bottom, 6)
            .settingsSearchTarget(text)
            .modifier(SettingsSectionMark(title: text))
    }
}

/// 11 pt secondary note under a card.
struct SettingsFootnote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: DesignScale.Text.caption)).foregroundStyle(.secondary)
            .padding(.leading, SettingsMetrics.cardRowInset)
            .padding(.top, 6)
            .fixedSize(horizontal: false, vertical: true)
    }
}

typealias SettingsFeatureCard = SettingsCard

/// Arc frames each Max picture in white: 3 pt round an 88×56 tile with 5 pt corners.
struct SettingsPictureFrame<Content: View>: View {
    /// The framed picture's height: the tile and 3 pt above and below.
    static var height: CGFloat { 62 }
    @ViewBuilder let content: Content
    var body: some View {
        content
            .frame(width: SettingsMetrics.pictureWidth, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: SettingsMetrics.pictureCorner, style: .continuous))
            .padding(SettingsMetrics.pictureBorder)
            .background(RoundedRectangle(cornerRadius: SettingsMetrics.pictureFrameCorner, style: .continuous).fill(Color.white))
            .accessibilityHidden(true)
    }
}

/// One setting as Arc's Max pane draws a feature: the picture of what it does, its name over a
/// line saying what changes, the control on the right. Only settings that change how OpenBrowser looks
/// get a picture; the rest are SettingsPlainRow and SettingsToggleRow. `below` holds what belongs to the setting
/// under its description: a duration menu, a button, a narrower option.
/// The description says only what the name can't: a shortcut, a consequence, an exception (UI/UX audit S3). One that
/// restates the name is left out (an empty string), and the row is its name alone.
struct SettingsFeatureRow<Picture: View, Trailing: View, Below: View>: View {
    let title: String
    let detail: Text?
    private var isExpanded: Binding<Bool>?
    @ViewBuilder let picture: Picture
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let below: Below

    init(_ title: String, detail: Text?, @ViewBuilder picture: () -> Picture,
         @ViewBuilder trailing: () -> Trailing, @ViewBuilder below: () -> Below = { EmptyView() }) {
        self.title = title
        self.detail = detail
        self.picture = picture()
        self.trailing = trailing()
        self.below = below()
    }

    init(_ title: String, detail: String, isExpanded: Binding<Bool>? = nil, @ViewBuilder picture: () -> Picture,
         @ViewBuilder trailing: () -> Trailing, @ViewBuilder below: () -> Below = { EmptyView() }) {
        self.init(title, detail: detail.isEmpty ? nil : Text(detail), picture: picture, trailing: trailing, below: below)
        self.isExpanded = isExpanded
    }

    private var hasPicture: Bool { Picture.self != EmptyView.self }
    @State private var size = SettingsRowSizeProbe()

    var body: some View {
        HStack(alignment: .center, spacing: SettingsMetrics.pictureSpacing) {
            if hasPicture {
                SettingsPictureFrame { picture }
                    .onAppear { SettingsShownRows.pictureAppeared(title) }
                    .onDisappear { SettingsShownRows.pictureDisappeared(title) }
            }
            VStack(alignment: .leading, spacing: hasPicture ? 4 : 2) {
                VStack(alignment: .leading, spacing: hasPicture ? 4 : 2) {
                    if let isExpanded {
                        Button { isExpanded.wrappedValue.toggle() } label: {
                            HStack(spacing: 6) {
                                Text(title).font(.system(size: DesignScale.Text.body))
                                Image(systemName: isExpanded.wrappedValue ? "chevron.down" : "chevron.forward")
                                    .font(.system(size: DesignScale.Text.badge, weight: .semibold)).foregroundStyle(.secondary)
                                    .accessibilityHidden(true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(isExpanded.wrappedValue ? "Expanded" : "Collapsed")
                    } else {
                        Text(title).font(.system(size: DesignScale.Text.body))
                    }
                    if let detail {
                        detail
                            .font(.system(size: DesignScale.Text.caption)).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .settingsRowHeight(size, \.detail)
                    }
                }
                .settingsRowHeight(size, \.text)
                below
                    .font(.system(size: DesignScale.Text.caption))
                    .controlSize(.small)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
                .settingsRowHeight(size, \.control)
        }
        .padding(.horizontal, SettingsMetrics.cardRowInset)
        .padding(.vertical, hasPicture ? 10 : 9)
        .settingsRowLayout(title, pictured: hasPicture)
        .settingsSearchTarget(title)
        .onAppear { if SettingsRowSizes.measuring { size.show(title, pictured: hasPicture) } }
        .onDisappear { if SettingsRowSizes.measuring { size.hide() } }
    }
}

/// A row's measured heights, kept in `SettingsRowSizes` while it shows, for `openbrowser://debug?settingsLayout`
/// (SettingsRowFit says what doesn't fit). Only a scripted OpenBrowser measures.
@MainActor
final class SettingsRowSizeProbe {
    private let id = UUID()
    private var title: String?
    private var pictured = false
    var text: CGFloat = 0 { didSet { publish() } }
    var detail: CGFloat = 0 { didSet { publish() } }
    var control: CGFloat = 0 { didSet { publish() } }

    func show(_ title: String, pictured: Bool) {
        self.title = title
        self.pictured = pictured
        publish()
    }

    func hide() {
        title = nil
        SettingsRowSizes.rows[id] = nil
    }

    private func publish() {
        guard let title else { return }
        SettingsRowSizes.rows[id] = SettingsRowSize(title: title, picture: pictured ? Double(SettingsPictureFrame<EmptyView>.height) : nil,
                                                    text: Double(text),
                                                    detailLines: detail > 0 ? max(1, Int((detail / SettingsRowSizes.line).rounded())) : 0,
                                                    control: Double(control))
    }
}

/// Every shown Settings row's heights (SettingsRowSizeProbe).
@MainActor
enum SettingsRowSizes {
    static var rows: [UUID: SettingsRowSize] = [:]
    /// Only a scripted OpenBrowser (scenarios, OPENBROWSER_COMMAND_FILE) measures its rows: nobody else reads them.
    nonisolated static let measuring = ProcessInfo.processInfo.environment["OPENBROWSER_COMMAND_FILE"] != nil
    /// A description's line: 11 pt system type.
    static let line = NSLayoutManager().defaultLineHeight(for: .systemFont(ofSize: DesignScale.Text.caption))
}

private struct SettingsRowHeight: ViewModifier {
    let probe: SettingsRowSizeProbe
    let part: ReferenceWritableKeyPath<SettingsRowSizeProbe, CGFloat>

    func body(content: Content) -> some View {
        if SettingsRowSizes.measuring {
            content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { probe[keyPath: part] = $0 }
        } else {
            content
        }
    }
}

extension View {
    /// Records this part's height in the row's probe, in a scripted OpenBrowser only.
    func settingsRowHeight(_ probe: SettingsRowSizeProbe, _ part: ReferenceWritableKeyPath<SettingsRowSizeProbe, CGFloat>) -> some View {
        modifier(SettingsRowHeight(probe: probe, part: part))
    }
}

/// A setting that doesn't change how OpenBrowser looks: no picture, just its name, what it does and the
/// control on the right.
struct SettingsPlainRow<Trailing: View, Below: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let below: Below

    init(_ title: String, detail: String, @ViewBuilder trailing: () -> Trailing,
         @ViewBuilder below: () -> Below = { EmptyView() }) {
        self.title = title
        self.detail = detail
        self.trailing = trailing()
        self.below = below()
    }

    var body: some View {
        SettingsFeatureRow(title, detail: detail, picture: { EmptyView() }, trailing: { trailing }, below: { below })
    }
}

/// A plain row whose control is a switch. Off and greyed while `enabled` is false.
struct SettingsToggleRow<Below: View>: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool
    var enabled = true
    @ViewBuilder let below: Below

    init(_ title: String, detail: String, isOn: Binding<Bool>, enabled: Bool = true,
         @ViewBuilder below: () -> Below = { EmptyView() }) {
        self.title = title
        self.detail = detail
        self._isOn = isOn
        self.enabled = enabled
        self.below = below()
    }

    var body: some View {
        SettingsSwitchRow(title, detail: detail, isOn: $isOn, enabled: enabled, picture: { EmptyView() }, below: { below })
    }
}

/// A picture row whose control is a switch. Off and greyed while `enabled` is false.
struct SettingsSwitchRow<Picture: View, Below: View>: View {
    let title: String
    let detail: Text?
    @Binding var isOn: Bool
    var enabled = true
    @ViewBuilder let picture: Picture
    @ViewBuilder let below: Below

    init(_ title: String, detail: Text?, isOn: Binding<Bool>, enabled: Bool = true,
         @ViewBuilder picture: () -> Picture, @ViewBuilder below: () -> Below = { EmptyView() }) {
        self.title = title
        self.detail = detail
        self._isOn = isOn
        self.enabled = enabled
        self.picture = picture()
        self.below = below()
    }

    init(_ title: String, detail: String, isOn: Binding<Bool>, enabled: Bool = true,
         @ViewBuilder picture: () -> Picture, @ViewBuilder below: () -> Below = { EmptyView() }) {
        self.init(title, detail: detail.isEmpty ? nil : Text(detail), isOn: isOn, enabled: enabled, picture: picture, below: below)
    }

    var body: some View {
        SettingsFeatureRow(title, detail: detail, picture: { picture }, trailing: {
            Toggle(L10n.lookup(title), isOn: Binding(get: { isOn && enabled }, set: { isOn = $0 }))
                .settingsSwitch().labelsHidden()
                .disabled(!enabled)
        }, below: { below })
    }
}

/// A menu under a setting's description: "After: [12 hours]".
struct SettingsInlinePicker<Value: Hashable, Options: View>: View {
    let label: String
    @Binding var selection: Value
    var enabled = true
    @ViewBuilder let options: Options
    var body: some View {
        HStack(spacing: 6) {
            Text(L10n.lookup(label)).foregroundStyle(enabled ? .primary : .secondary)
            Picker(L10n.lookup(label), selection: $selection) { options }
                .labelsHidden()
                .fixedSize()
                .disabled(!enabled)
        }
    }
}

private struct SettingsNestedKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// A pane shown inside another tab's pane (Tabs' cards in General, Performance in Advanced): its
    /// sections go into the outer pane's scroll view instead of making a second one.
    var settingsNested: Bool {
        get { self[SettingsNestedKey.self] }
        set { self[SettingsNestedKey.self] = newValue }
    }
}

extension View {
    /// This pane's sections join the pane around it (see `settingsNested`).
    func settingsNested() -> some View { environment(\.settingsNested, true) }
}

/// Card-style pane body: 20 pt below the tabs, 64 pt from the sides, scrolling.
struct SettingsCardPane<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.settingsNested) private var nested

    var body: some View {
        if nested {
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            SettingsScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
                    .settingsContentFrame()
                    .padding(.horizontal, SettingsMetrics.paneInset)
                    .padding(.top, SettingsMetrics.paneTop)
                    .padding(.bottom, SettingsMetrics.paneBottom)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.automatic)
        }
    }
}

/// A one-line card row with a switch, as most of Arc's rows are: the name on the left, the switch on the right.
struct SettingsSwitchLine<Note: View>: View {
    let title: String
    @Binding var isOn: Bool
    var enabled = true
    @ViewBuilder let note: Note

    init(_ title: String, isOn: Binding<Bool>, enabled: Bool = true, @ViewBuilder note: () -> Note = { EmptyView() }) {
        self.title = title
        self._isOn = isOn
        self.enabled = enabled
        self.note = note()
    }

    var body: some View {
        SettingsCardRow {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: DesignScale.Text.body))
                note
            }
        } trailing: {
            Toggle(L10n.lookup(title), isOn: Binding(get: { isOn && enabled }, set: { isOn = $0 }))
                .settingsSwitch().labelsHidden()
                .disabled(!enabled).opacity(enabled ? 1 : 0.5)
        }
        .environment(\.settingsRowTitle, title)
        .settingsSearchTarget(title)
    }
}

/// Arc's rule between a pane's groups (Links): a hairline across the pane's width.
struct SettingsRule: View {
    var body: some View { Rectangle().fill(Color.settingsHairline).frame(height: 1) }
}

/// A line of body text over a card (Arc's Links and Max panes explain themselves in 13 pt before the rows).
struct SettingsBlurb: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: DesignScale.Text.body))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, SettingsMetrics.cardRowInset)
    }
}

/// The picture bands at the top of Arc's Max and Links panes end in a wavy edge, a scallop every 17 pt.
struct SettingsScallopedBand: Shape {
    var wave: CGFloat = 4
    var period: CGFloat = 17
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let base = rect.maxY - wave
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: base))
        var x = rect.maxX
        while x > rect.minX {
            let next = max(x - period, rect.minX)
            p.addQuadCurve(to: CGPoint(x: next, y: base), control: CGPoint(x: (x + next) / 2, y: base + wave * 2))
            x = next
        }
        p.closeSubpath()
        return p
    }
}

/// A row of Arc's Advanced tab: a 20 pt coloured tile with its glyph, the name, the switch.
struct SettingsTileRow: View {
    enum Tile {
        case blue, green, red, purple
        var color: Color {
            switch self {
            case .blue: return Color(.sRGB, red: 0.2, green: 0.5, blue: 1)
            case .green: return Color(.sRGB, red: 0.3, green: 0.8, blue: 0.4)
            case .red: return Color(.sRGB, red: 0.93, green: 0.3, blue: 0.28)
            case .purple: return Color(.sRGB, red: 0.8, green: 0.3, blue: 0.9)
            }
        }
    }

    let title: String
    let symbol: String
    let tile: Tile
    @Binding var isOn: Bool

    init(_ title: String, symbol: String, tile: Tile, isOn: Binding<Bool>) {
        self.title = title
        self.symbol = symbol
        self.tile = tile
        self._isOn = isOn
    }

    var body: some View {
        SettingsCardRow {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: DesignScale.Text.badge, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(RoundedRectangle(cornerRadius: SettingsMetrics.tileCorner, style: .continuous).fill(tile.color))
                Text(title).font(.system(size: DesignScale.Text.body))
            }
        } trailing: {
            Toggle(L10n.lookup(title), isOn: $isOn).settingsSwitch().labelsHidden()
        }
        .environment(\.settingsRowTitle, title)
        .settingsSearchTarget(title)
    }
}

/// Settings ▸ Pages ▸ Margin (Ideas #366): a slider over PageMargin.range in whole points, its value beside it.
/// The window follows while it moves. Greyed while Edge to edge is on, which takes the margin away.
struct SettingsMarginSlider: View {
    @Binding var margin: Double
    var enabled = true

    var body: some View {
        SettingsPointsSlider("Margin", value: $margin, range: PageMargin.range, clamp: PageMargin.clamped,
                             enabled: enabled, disabledValue: 0)
    }
}

/// A slider in whole points with its value beside it: Settings ▸ Pages ▸ Margin, Settings ▸ Tabs ▸ Tab height and
/// Text size. What it shows and sets is `clamp`ed, so a stored value outside `range` shows as the nearest one.
struct SettingsPointsSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let clamp: (Double) -> Double
    var enabled = true
    /// What it reads while greyed (Margin: Edge to edge's 0 pt).
    var disabledValue: Double?
    /// Points, percent, or an empty unit for a count (Favorites per row).
    var unit = "pt"
    /// How far one notch moves it. Each step draws a tick under the slider, so keep the count near the others' 5 to 17.
    var step: Double = 1

    init(_ label: String, value: Binding<Double>, range: ClosedRange<Double>, clamp: @escaping (Double) -> Double,
         enabled: Bool = true, disabledValue: Double? = nil, unit: String = "pt", step: Double = 1) {
        self.unit = unit
        self.step = step
        self.label = label
        self._value = value
        self.range = range
        self.clamp = clamp
        self.enabled = enabled
        self.disabledValue = disabledValue
    }

    var body: some View {
        HStack(spacing: 8) {
            Slider(value: Binding(get: { clamp(value) }, set: { value = clamp($0) }), in: range, step: step) { Text(L10n.lookup(label)) }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 120)
            Text("\(Int(enabled ? clamp(value) : disabledValue ?? clamp(value)))\(unit == "pt" ? " pt" : unit)")
                .font(.system(size: DesignScale.Text.caption).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 32, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
    }
}

// MARK: - Search (Discussion #1089)

private struct SettingsHighlightKey: EnvironmentKey { static let defaultValue: String? = nil }

extension EnvironmentValues {
    /// The title of the row a Settings search picked: its pane scrolls to it and lights it for a moment.
    var settingsHighlight: String? {
        get { self[SettingsHighlightKey.self] }
        set { self[SettingsHighlightKey.self] = newValue }
    }
}

extension View {
    /// A row Settings search can go to by its title (SettingsEntry.target): its pane's scroll view finds it by
    /// this anchor, and it lights up while it is the one picked.
    func settingsSearchTarget(_ title: String) -> some View { modifier(SettingsSearchTarget(title: title)) }
}

/// What a row's anchor in its pane's scroll view is called (SwiftUI `.id`), so a picked result can be scrolled to.
private func settingsSearchAnchor(_ title: String) -> String { "settings-row:" + title }

/// The rows the open Settings pane holds, by title, for `openbrowser://debug?settingsRows` (SettingsGate hides rows).
@MainActor
enum SettingsShownRows {
    private(set) static var counts: [String: Int] = [:]
    static func contains(_ title: String) -> Bool { (counts[title] ?? 0) > 0 }
    static func appeared(_ title: String) { counts[title, default: 0] += 1 }
    static func disappeared(_ title: String) { counts[title] = max(0, (counts[title] ?? 0) - 1) }

    /// The shown rows that carry a picture, for `openbrowser://debug?settingsPictures` (Victor, 11 Dec 2026: rows moved into
    /// pages had lost theirs).
    private(set) static var pictured: [String: Int] = [:]
    static func hasPicture(_ title: String) -> Bool { (pictured[title] ?? 0) > 0 }
    static func pictureAppeared(_ title: String) { pictured[title, default: 0] += 1 }
    static func pictureDisappeared(_ title: String) { pictured[title] = max(0, (pictured[title] ?? 0) - 1) }
}

// MARK: - Row layout (openbrowser://debug?settingsLayout)

private struct SettingsCardIDKey: EnvironmentKey { static let defaultValue: UUID? = nil }

extension EnvironmentValues {
    /// The card a row sits in, so `SettingsRowLayout` can tell a card's rows apart from the next card's.
    var settingsCardID: UUID? {
        get { self[SettingsCardIDKey.self] }
        set { self[SettingsCardIDKey.self] = newValue }
    }
    /// The title a SettingsCardRow goes by in `SettingsRowLayout`, set by the row kind built on it (SettingsTileRow).
    var settingsRowTitle: String? {
        get { self[SettingsRowTitleKey.self] }
        set { self[SettingsRowTitleKey.self] = newValue }
    }
}

private struct SettingsRowTitleKey: EnvironmentKey { static let defaultValue: String? = nil }

/// Where each shown card row starts and whether it carries a picture, for `openbrowser://debug?settingsLayout`
/// (SettingsRowAlignment says what is out of line).
@MainActor
enum SettingsRowLayout {
    private(set) static var rows: [UUID: SettingsLaidOutRow] = [:]
    static func set(_ id: UUID, _ row: SettingsLaidOutRow) { rows[id] = row }
    static func remove(_ id: UUID) { rows[id] = nil }
    /// Rows out of line (SettingsRowAlignment), then rows that don't fit (SettingsRowFit).
    static func problems() -> [String] {
        SettingsRowAlignment.problems(in: Array(rows.values)) + SettingsRowFit.problems(in: Array(SettingsRowSizes.rows.values))
    }
}

private struct SettingsRowLayoutProbe: ViewModifier {
    let title: String?
    let pictured: Bool
    @Environment(\.settingsCardID) private var card
    @Environment(\.settingsRowTitle) private var rowTitle
    @State private var id = UUID()
    @State private var minX: CGFloat?

    private var row: (CGFloat) -> SettingsLaidOutRow {
        { SettingsLaidOutRow(title: title ?? rowTitle, card: card, pictured: pictured, minX: Double($0)) }
    }

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: { x in
                minX = x
                SettingsRowLayout.set(id, row(x))
            }
            .onAppear { if let minX { SettingsRowLayout.set(id, row(minX)) } }
            .onDisappear { SettingsRowLayout.remove(id) }
    }
}

extension View {
    /// Records the row for `SettingsRowLayout`: where it starts on the page and whether it has a picture.
    @ViewBuilder func settingsRowLayout(_ title: String?, pictured: Bool) -> some View {
        if SettingsRowSizes.measuring { modifier(SettingsRowLayoutProbe(title: title, pictured: pictured)) } else { self }
    }
}

/// How many lines each probed label takes, for `openbrowser://debug?settingsLabels`: a short name squeezed onto two lines by
/// the control beside it (Tab size's "Corners" came out as "Corner" over "s").
@MainActor
enum SettingsLabelLines {
    private(set) static var lines: [String: Int] = [:]
    static func set(_ name: String, _ count: Int) { lines[name] = count }
    static func remove(_ name: String) { lines[name] = nil }
}

extension View {
    @ViewBuilder func settingsLabelLines(_ name: String, fontSize: CGFloat) -> some View {
        if SettingsRowSizes.measuring {
            onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                let line = NSLayoutManager().defaultLineHeight(for: .systemFont(ofSize: fontSize))
                SettingsLabelLines.set(name, max(1, Int((height / line).rounded())))
            }
            .onDisappear { SettingsLabelLines.remove(name) }
        } else { self }
    }
}

private struct SettingsSearchTarget: ViewModifier {
    let title: String
    @Environment(\.settingsHighlight) private var highlight

    func body(content: Content) -> some View {
        let lit = highlight == title
        content
            .onAppear { SettingsShownRows.appeared(title) }
            .onDisappear { SettingsShownRows.disappeared(title) }
            .background {
                RoundedRectangle(cornerRadius: SettingsMetrics.cardCorner, style: .continuous)
                    .fill(Color.settingsAccent.opacity(lit ? 0.18 : 0))
                    .animation(.easeOut(duration: lit ? DesignScale.Motion.fast : 0.6), value: lit)  // the lit row lingers as it fades, longer than `slow`
            }
            .id(settingsSearchAnchor(title))
    }
}

/// A pane's vertical scroll view that brings the row a Settings search picked into view, and the section a click in
/// the list down the left picked to the top (UI/UX audit S4). On a tab of one page it tells the list where its
/// headers are (SettingsSectionSpy).
struct SettingsScrollView<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.settingsHighlight) private var highlight
    @Environment(\.settingsJump) private var jump
    @Environment(\.settingsSections) private var sections
    @State private var spy = SettingsSectionSpy()

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 0).id(SettingsSectionSpy.top)
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(SettingsSectionSpy.space)).minY } action: {
                            spy.atTop = $0 >= -1
                        }
                    content
                }
            }
            .coordinateSpace(name: SettingsSectionSpy.space)
            .environment(\.settingsSectionSpy, sections == nil ? nil : spy)
            // A scroll view inside this one doesn't report: this one is the page's.
            .environment(\.settingsSections, nil)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { spy.height = Double($0) }
            .onAppear {
                spy.attach(sections?.moved)
                reveal(proxy)
            }
            .onChange(of: highlight) { _, _ in reveal(proxy) }
            .onChange(of: jump) { _, jump in go(to: jump, proxy) }
        }
    }

    private func reveal(_ proxy: ScrollViewProxy) {
        guard let highlight else { return }
        // After the pane has laid out its rows: a tab switch and the scroll come in one go otherwise.
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: DesignScale.Motion.base)) { proxy.scrollTo(settingsSearchAnchor(highlight), anchor: .center) }
        }
    }

    private func go(to jump: SettingsJump?, _ proxy: ScrollViewProxy) {
        guard let jump else { return }
        let anchor: String
        switch jump.target {
        case .section(let title): anchor = settingsSearchAnchor(title)
        case .top, .page: anchor = SettingsSectionSpy.top
        }
        withAnimation(.easeInOut(duration: DesignScale.Motion.base)) { proxy.scrollTo(anchor, anchor: .top) }
    }
}

/// A click on a row of the list down the left of a tab of one page: its page scrolls to that section.
struct SettingsJump: Equatable {
    let target: SettingsListRow
    /// Counts the clicks, so a second click on the same row scrolls again.
    let serial: Int
}

/// Where the headers of a tab's one page are, as it scrolls, for the list down the left (SettingsSections).
@MainActor
final class SettingsSectionSpy {
    nonisolated static let space = "settings-page"
    static let top = "settings-page-top"
    private var report: (([SettingsHeaderMark], Double, Bool) -> Void)?
    var height: Double = 0 { didSet { if height != oldValue { publish() } } }
    /// The page is scrolled to its top.
    var atTop = true { didSet { if atTop != oldValue { publish() } } }
    private var marks: [String: Double] = [:]

    /// Reports to `report` from now on, starting with what it has: a page with no headers reports too, so its list
    /// shows the tab's own row.
    func attach(_ report: (([SettingsHeaderMark], Double, Bool) -> Void)?) {
        self.report = report
        publish()
    }

    func moved(_ title: String, to y: Double) {
        guard marks[title] != y else { return }
        marks[title] = y
        publish()
    }
    func gone(_ title: String) {
        guard marks.removeValue(forKey: title) != nil else { return }
        publish()
    }
    private func publish() {
        guard let report, height > 0 else { return }
        report(marks.map { SettingsHeaderMark(title: $0.key, y: $0.value) }.sorted { $0.y < $1.y }, height, atTop)
    }
}

/// A SettingsHeader tells its page's SettingsSectionSpy where it is.
private struct SettingsSectionMark: ViewModifier {
    let title: String
    @Environment(\.settingsSectionSpy) private var spy

    func body(content: Content) -> some View {
        if let spy {
            content
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(SettingsSectionSpy.space)).minY } action: {
                    spy.moved(title, to: Double($0))
                }
                .onDisappear { spy.gone(title) }
        } else {
            content
        }
    }
}

private struct SettingsJumpKey: EnvironmentKey { static let defaultValue: SettingsJump? = nil }
private struct SettingsSectionsKey: EnvironmentKey { static let defaultValue: SettingsSectionsSink? = nil }

/// Where a tab of one page reports its headers: the list down the left of the Settings window, for that tab.
struct SettingsSectionsSink {
    /// The headers where they are, top first; what shows is this tall; the page is at its top.
    let moved: ([SettingsHeaderMark], Double, Bool) -> Void
}
private struct SettingsSectionSpyKey: EnvironmentKey { static let defaultValue: SettingsSectionSpy? = nil }

extension EnvironmentValues {
    /// The section a click in the list picked last.
    var settingsJump: SettingsJump? {
        get { self[SettingsJumpKey.self] }
        set { self[SettingsJumpKey.self] = newValue }
    }
    /// The Settings a tab of one page reports its headers to, nil on a tab with pages.
    var settingsSections: SettingsSectionsSink? {
        get { self[SettingsSectionsKey.self] }
        set { self[SettingsSectionsKey.self] = newValue }
    }
    fileprivate var settingsSectionSpy: SettingsSectionSpy? {
        get { self[SettingsSectionSpyKey.self] }
        set { self[SettingsSectionSpyKey.self] = newValue }
    }
}

/// Where each Settings page's content sits in the window ("general", "design/sidebar"), and the list's width, for
/// `openbrowser://debug?settingsList` (UI/UX audit S4: 556 pt at x 244 on every tab).
@MainActor
enum SettingsContentFrame {
    static var frames: [String: CGRect] = [:]
    static var list: CGFloat?
}

private struct SettingsPlaceNameKey: EnvironmentKey { static let defaultValue = "" }

extension EnvironmentValues {
    /// The Settings page a pane is drawn for, by name (SettingsPlace.name).
    var settingsPlaceName: String {
        get { self[SettingsPlaceNameKey.self] }
        set { self[SettingsPlaceNameKey.self] = newValue }
    }
}

private struct SettingsContentFrameProbe: ViewModifier {
    @Environment(\.settingsPlaceName) private var place

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { SettingsContentFrame.frames[place] = $0 }
    }
}

extension View {
    /// This is the page's content, measured for `SettingsContentFrame`.
    @ViewBuilder func settingsContentFrame() -> some View {
        if SettingsRowSizes.measuring { modifier(SettingsContentFrameProbe()) } else { self }
    }
}
