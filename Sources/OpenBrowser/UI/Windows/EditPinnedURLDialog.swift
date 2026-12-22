import SwiftUI

/// Arc 1.171's "Edit Pinned URL" dialog (a pinned tab's or favorite's Edit Pinned URL…),
/// measured from a 2x capture (1 Nov, #54): a 393 × 265 pt card over the dimmed window, the
/// saved URL selected in its field. Arc's capture is Dark mode; like AppDialog's sheets it takes the
/// app's appearance (DialogPalette) and asks in their field. Arc enables Save for any text; OpenBrowser
/// only for an address (TypedURL.pinnedDestination), so a search or a script can't become the pinned page.
struct EditPinnedURLDialog: View {
    let onSave: (String) -> Void
    let onCancel: () -> Void
    @State private var text: String
    @Environment(\.dialogPalette) private var palette

    init(url: String, onSave: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
        self.onSave = onSave
        self.onCancel = onCancel
        _text = State(initialValue: url)
    }

    private var destination: String? { TypedURL.pinnedDestination(text) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.tr("Edit Pinned URL"))
                .font(.system(size: 17.5, weight: .semibold))
                .foregroundStyle(Color(palette.title))
                .frame(height: 21, alignment: .top)
                .padding(.top, 55)
                .padding(.leading, 37.5)
            Text(L10n.tr("This is what opens first when you click this tab or its favicon."))
                .font(.system(size: 14))
                .lineSpacing(0.8)
                .foregroundStyle(Color(palette.body))
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 304, height: 35, alignment: .topLeading)
                .padding(.top, 16)
                .padding(.leading, 37.5)
            DialogTextField(text: $text, placeholder: L10n.tr("Enter a URL…")) { if let destination { onSave(destination) } }
                .frame(width: 318)
                .padding(.top, 15.5)
                .padding(.leading, 37.5)
            HStack(spacing: 7) {
                Spacer()
                DialogButton(title: L10n.tr("Cancel"), key: "ESC", enabled: true, style: .secondary, badge: CGSize(width: 35, height: 20), action: onCancel)
                    .keyboardShortcut(.cancelAction)
                DialogButton(title: L10n.tr("Save"), key: "↩", enabled: destination != nil, style: .accent, badge: CGSize(width: 27, height: 20)) {
                    if let destination { onSave(destination) }
                }
            }
            .padding(.top, 21)
            .padding(.trailing, 28)
            Spacer(minLength: 0)
        }
        .frame(width: 393, height: 265)
        .modifier(DialogSurface())
    }
}
