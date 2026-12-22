import SwiftUI

/// The profile picked for a space: Default (nil), an existing one, or a new one to make.
enum SpaceProfileChoice: Hashable {
    case existing(UUID?)
    case new
}

/// A new space in a window with no spaces of its own (incognito, Blank), which has no sidebar page to put Arc's
/// Create a Space in: that page's parts on OpenBrowser's dialog card (DialogSurface, the app's appearance). The title and
/// line, the name field with its icon button (Arc's icon picker in a popover), a row of the themes a new space starts on
/// with the theme editor one click further, the profile and search engine, and Cancel `ESC` / Create Space `↩` at the
/// right as on every dialog. Other windows make a space on the Create a Space page, and edit one from its menu.
struct SpaceEditorView: View {
    let profiles: [BrowserProfile]
    /// The Default profile's name (#666).
    let defaultProfileName: String
    /// The Search Engine picker's rows (#306) and the name of the default it falls back to.
    let searchEngines: [ChromiumSearchEngine]
    let defaultEngineName: String
    /// Title, icon, theme, profile, a new profile's name, and the search engine's keyword (nil: default).
    let onSave: (String, SpaceIcon, SpaceTheme, SpaceProfileChoice, String, String?) -> Void
    let onCancel: () -> Void

    @Environment(\.dialogPalette) private var palette
    @State private var title: String
    /// Saved as it is: an untouched symbol or empty icon stays what it was (#205).
    @State private var icon: SpaceIcon
    @State private var pickingIcon = false
    @State private var theme: SpaceTheme
    @State private var editingTheme = false
    @State private var profile: SpaceProfileChoice
    @State private var newProfileName = ""
    /// The engine's keyword; empty is the default.
    @State private var searchEngine: String
    @FocusState private var nameFocused: Bool

    static let width: CGFloat = 450

    /// `initialProfile` is the space's starting profile (Arc: the focused space's).
    init(profiles: [BrowserProfile], defaultProfileName: String = ProfileNames.defaultName, initialProfile: UUID? = nil,
         searchEngines: [ChromiumSearchEngine] = [], defaultEngineName: String = "Google",
         onSave: @escaping (String, SpaceIcon, SpaceTheme, SpaceProfileChoice, String, String?) -> Void, onCancel: @escaping () -> Void) {
        self.profiles = profiles
        self.defaultProfileName = defaultProfileName
        self.defaultEngineName = defaultEngineName
        self.searchEngines = searchEngines
        _searchEngine = State(initialValue: "")
        _profile = State(initialValue: .existing(initialProfile))
        self.onSave = onSave
        self.onCancel = onCancel
        _title = State(initialValue: "")
        _icon = State(initialValue: .newSpace)
        _theme = State(initialValue: SpaceColorPresets.newSpaceTheme())
    }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespaces) }
    private var trimmedProfileName: String { newProfileName.trimmingCharacters(in: .whitespaces) }
    private var canCreate: Bool { !trimmedTitle.isEmpty && (profile != .new || !trimmedProfileName.isEmpty) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Create a Space")
                .font(.system(size: 17.5, weight: .semibold))
                .foregroundStyle(Color(palette.title))
            Text("Separate your tabs for life, work, projects, and more.")
                .font(.system(size: 14))
                .foregroundStyle(Color(palette.body))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
            nameField.padding(.top, 18)
            themeRow.padding(.top, 16)
            choices.padding(.top, 14)
            if profile == .new {
                field(text: $newProfileName, placeholder: "Profile name")
                    .padding(.top, 10)
                Text("This Space will start fresh in your brand new Profile, signed out of every website.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color(palette.body))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
            HStack(spacing: 7) {
                Spacer()
                DialogButton(title: "Cancel", key: "ESC", enabled: true, style: .secondary, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                DialogButton(title: L10n.tr("Create Space"), key: "↩", enabled: canCreate, style: .accent, action: create)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, -10.5)
            .padding(.top, 30)
        }
        .padding(.horizontal, 38.5)
        .padding(.top, 38.5)
        .padding(.bottom, 28)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .modifier(DialogSurface(cornerRadius: 16))
        .onAppear { nameFocused = true }
    }

    private func create() {
        guard canCreate else { return }
        onSave(Space.limitedTitle(trimmedTitle), icon, theme, profile, trimmedProfileName, searchEngine.isEmpty ? nil : searchEngine)
    }

    // MARK: The name

    /// AppDialog's field with the space's icon at its start: a click opens Arc's icon picker (Emoji / Icon / Remove Icon).
    private var nameField: some View {
        HStack(spacing: 4) {
            Button { pickingIcon = true } label: {
                Group {
                    if icon == .none {
                        Image(systemName: "face.dashed").font(.system(size: 14)).foregroundStyle(Color(palette.body))
                    } else {
                        glyph(size: 16, color: Color(palette.fieldText))
                    }
                }
                .frame(width: 28, height: 24)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color(palette.fieldText).opacity(pickingIcon ? 0.14 : 0.07)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .arcTooltip(L10n.tr("Change Icon"))
            .accessibilityLabel(L10n.tr("Change Icon"))
            .popover(isPresented: $pickingIcon, arrowEdge: .bottom) {
                SpaceIconPicker(current: icon.emoji, currentSymbol: icon.symbol, currentImage: icon.image,
                                onPick: { icon = .emoji($0); pickingIcon = false },
                                onPickSymbol: { icon = .symbol($0); pickingIcon = false },
                                onPickImage: { icon = .image($0); pickingIcon = false },
                                onRemove: { icon = .none; pickingIcon = false })
            }
            TextField("", text: $title, prompt: Text("Space name…").foregroundStyle(Color(palette.fieldText).opacity(0.45)))
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .foregroundStyle(Color(palette.fieldText))
                .focused($nameFocused)
                // Return is Create Space's (its default-button shortcut), not the field's as well.
                .onChange(of: title) { _, value in title = Space.limitedTitle(value) }
        }
        .padding(.leading, 5)
        .padding(.trailing, 12)
        .modifier(DialogFieldBox(palette: palette))
    }

    private func field(text: Binding<String>, placeholder: String) -> some View {
        TextField("", text: text, prompt: Text(placeholder).foregroundStyle(Color(palette.fieldText).opacity(0.45)))
            .textFieldStyle(.plain)
            .font(.system(size: 14))
            .foregroundStyle(Color(palette.fieldText))
            .padding(.horizontal, 12)
            .modifier(DialogFieldBox(palette: palette))
    }

    /// The icon as the sidebar draws it: an emoji, a symbol in the given colour, or the user's picture in its own colours.
    @ViewBuilder
    private func glyph(size: CGFloat, color: Color) -> some View {
        switch icon {
        case .emoji(let e): Text(e).font(.system(size: size))
        case .symbol(let name): SpaceSymbolImage(name: name, size: size - 2, weight: .medium).foregroundStyle(color)
        case .image(let data):
            if let image = SpaceIconImage.image(data, points: size + 2) { Image(nsImage: image) }
        case .none: EmptyView()
        }
    }

    // MARK: The theme

    /// The nine themes a new space starts on, the one it has ringed, and the theme editor (Edit Theme Color…'s card:
    /// pad, presets, intensity, grain, Auto / Light / Dark) behind the brush, drawn in the theme as it is now.
    private var themeRow: some View {
        HStack(spacing: 8) {
            ForEach(Array(SpaceColorPresets.newSpaceThemes.enumerated()), id: \.offset) { index, preset in
                let picked = preset == theme
                Button { theme = preset } label: {
                    Circle()
                        .fill(Color(hex: SpaceColorPresets.brand[index]))
                        .frame(width: 22, height: 22)
                        .overlay(Circle().strokeBorder(Color(palette.title).opacity(0.12), lineWidth: 1))
                        .padding(3)
                        .overlay(Circle().strokeBorder(picked ? Color(palette.accentFill) : .clear, lineWidth: 2))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(SpaceColorPresets.pages[0].name(index))
                .accessibilityAddTraits(picked ? [.isSelected] : [])
            }
            Spacer(minLength: 0)
            Button { editingTheme = true } label: {
                ZStack {
                    SpaceBackground(palette: theme.palette)
                    Image(systemName: "paintbrush.fill").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.palette.textPrimary)
                }
                .frame(width: 28, height: 28)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(Color(palette.title).opacity(0.12), lineWidth: 1))
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .arcTooltip("Choose a Theme")
            .accessibilityLabel(L10n.tr("Choose a Theme"))
            .popover(isPresented: $editingTheme, arrowEdge: .trailing) {
                SpaceStyleEditor(theme: theme) { theme = $0 }
            }
        }
    }

    // MARK: Profile and search engine

    /// The Create a Space page's Profile row and OpenBrowser's Search Engine row (#306), as two menus on one line.
    private var choices: some View {
        HStack(spacing: 16) {
            choice("Profile", value: profileName) {
                Button(defaultProfileName) { profile = .existing(nil) }
                ForEach(profiles) { p in Button(p.name) { profile = .existing(p.id) } }
                Divider()
                Button("New Profile…") { profile = .new }
            }
            .arcTooltip(SpaceCreationView.profileNote)
            choice("Search", value: engineName) {
                Button("Default (\(defaultEngineName))") { searchEngine = "" }
                Divider()
                ForEach(searchEngines, id: \.keyword) { e in Button(e.name) { searchEngine = e.keyword } }
            }
            .arcTooltip(SpaceCreationView.searchNote)
            Spacer(minLength: 0)
        }
    }

    private var profileName: String {
        switch profile {
        case .new: return "New Profile"
        case .existing(let id): return id.flatMap { id in profiles.first { $0.id == id }?.name } ?? defaultProfileName
        }
    }

    private var engineName: String {
        searchEngine.isEmpty ? "Default" : searchEngines.first { $0.keyword == searchEngine }?.name ?? searchEngine
    }

    private func choice<Items: View>(_ label: String, value: String, @ViewBuilder items: () -> Items) -> some View {
        HStack(spacing: 6) {
            Text(label).font(.system(size: 13)).foregroundStyle(Color(palette.body))
            Menu { items() } label: {
                HStack(spacing: 4) {
                    Text(value).lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color(palette.label))
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(palette.secondaryFill)))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color(palette.secondaryEdge), lineWidth: 1))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("\(label): \(value)")
        }
    }
}

/// AppDialog's field box: 37 pt, 6 pt corners, the palette's fill and 1 pt edge.
private struct DialogFieldBox: ViewModifier {
    let palette: DialogPalette

    func body(content: Content) -> some View {
        content
            .frame(height: 37)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(palette.fieldFill)))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color(palette.fieldEdge), lineWidth: 1))
    }
}

extension Color {
    var hexString: String {
        let ns = NSColor(self).usingColorSpace(.sRGB) ?? .gray
        return String(format: "#%02X%02X%02X", Int(round(ns.redComponent * 255)), Int(round(ns.greenComponent * 255)), Int(round(ns.blueComponent * 255)))
    }
}
