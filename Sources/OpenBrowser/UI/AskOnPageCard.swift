import AppKit
import Observation
import SwiftUI

/// Ask on Page in the find bar (AskOnPageBar). The window's service alone owns requests and dialogue.
@MainActor
@Observable
final class AskOnPageState {
    let service: AskOnPageService
    var enabled = false
    var canAsk = false
    /// The card follows its own effective appearance, independently of the space (#408).
    var tone = AskOnPageTone(themeHex: "#DDDDDD")
    /// The whole bar's height: its row, and the conversation under it.
    var height: CGFloat = AskOnPageMetrics.rowHeight
    /// The row and the hairline under it, which the conversation's room leaves out.
    let inputHeight: CGFloat = AskOnPageMetrics.rowHeight + 1
    /// The bar shows Ask: grown, with the pill (AskOnPageBar.shows).
    var showsAsk = false
    /// The find bar's width while it finds, Ask's while it shows Ask or a conversation is open (AskOnPageBar.width).
    var barWidth = AskOnPageBar.findWidth
    var availableSize = CGSize(width: AskOnPageLayout.maximumWidth, height: CGFloat.greatestFiniteMagnitude)
    var width: CGFloat { min(barWidth, availableSize.width) }
    var conversationHeightLimit: CGFloat {
        AskOnPageLayout.conversationHeight(content: AskOnPageLayout.maximumConversationHeight,
                                          input: inputHeight, available: availableSize.height)
    }

    init(service: AskOnPageService) { self.service = service }
    var inConversation: Bool { !service.messages.isEmpty || service.current != nil }
}

enum AskOnPageMetrics {
    /// The find bar's row (FindBarLayout): the bar Ask grows from.
    static let rowHeight: CGFloat = FindBarLayout.size.height
    /// A card over the page (OverPageCard, UI audit C3).
    static let radius: CGFloat = OverPageCard.radius
}

/// One window's existing card and Find callbacks, backed by exactly one guided service.
@MainActor
final class AskOnPageController {
    let state: AskOnPageState
    let service: AskOnPageService
    private let overlay: OverlayState
    var onFind: (String, Bool) -> Void = { _, _ in }
    var onClose: () -> Void = {}
    var canAskFromFind: (String, Bool) -> Bool = { _, _ in false }
    var onResize: () -> Void = {}
    private(set) lazy var view: NSView = makeView()

    init(overlay: OverlayState, service: AskOnPageService) {
        self.overlay = overlay
        self.service = service
        state = AskOnPageState(service: service)
    }

    var size: NSSize { NSSize(width: state.width, height: min(state.height, state.availableSize.height)) }
    func constrain(to available: CGSize) {
        let size = CGSize(width: max(0, available.width), height: max(0, available.height))
        if state.availableSize != size { state.availableSize = size }
    }
    func setTone(themeHex: String) { state.tone = AskOnPageTone(themeHex: themeHex) }

    /// The conversation, under the find bar's row (FindBarView hosts it); the bar's own card is behind both.
    private func makeView() -> NSView {
        let host = NSHostingView(rootView: AskOnPageView(state: state, controller: self))
        host.sizingOptions = []
        host.safeAreaRegions = []
        return host
    }

    /// What the find bar shows of Ask, read inside its observation (AskOnPageBar).
    struct Bar: Equatable {
        /// The setting on and the model ready: the bar can grow into Ask.
        let offered: Bool
        /// This page can be asked about.
        let canAsk: Bool
        let inConversation: Bool
        /// Return asks with the field as it is: the bar is grown and shows the pill.
        let asks: Bool
    }

    /// Whether Return asks with the field as it is, by the same evidence `submit` takes (a final none for exactly these
    /// words), held while the page searches the words just typed (AskOnPageBar.shows).
    var bar: Bar {
        let canAsk = state.enabled && state.canAsk, query = overlay.findQuery
        let pending = !overlay.findFinal && (overlay.findMatchCount ?? 0) == 0
        let asks = AskOnPageBar.shows(query: query, finalZero: canAskFromFind(query, true), pending: pending,
                                      showing: state.showsAsk, inConversation: state.inConversation, canAsk: canAsk)
        return Bar(offered: state.enabled, canAsk: canAsk, inConversation: state.inConversation, asks: asks)
    }

    /// The bar grows to Ask's width while it shows Ask or a conversation is open, and back to the find bar's.
    func barChanged(asks: Bool) {
        if state.showsAsk != asks { state.showsAsk = asks }
        let width = AskOnPageBar.width(asks: asks, inConversation: state.inConversation)
        guard state.barWidth != width else { return }
        state.barWidth = width
        onResize()
    }

    /// Esc in the bar: the answer goes, then the words the page hasn't, then the bar (AskOnPageBar.escape).
    func escape() {
        switch AskOnPageBar.escape(asks: state.showsAsk, inConversation: state.inConversation) {
        case .endConversation:
            service.clear()
            // Typing didn't find during the conversation: what the field holds is searched now, as the find bar's.
            if !overlay.findQuery.isEmpty { onFind(overlay.findQuery, true) }
        case .clear: overlay.findQuery = ""
        case .close: onClose()
        }
    }

    func heightChanged(_ h: CGFloat) {
        let h = ceil(h)
        guard abs(h - state.height) >= 0.5 else { return }
        state.height = h
        onResize()
    }

    func submit(shift: Bool) {
        service.refresh()
        switch AskOnPagePolicy.returnKey(query: overlay.findQuery,
            finalZero: canAskFromFind(overlay.findQuery, !shift), inConversation: state.inConversation,
            canAsk: state.enabled && state.canAsk, forward: !shift) {
        case .nextMatch?: onFind(overlay.findQuery, !shift)
        case .ask?: ask(overlay.findQuery)
        case nil: break
        }
    }

    func pageChanged(canAsk: Bool) {
        service.refresh()
        state.canAsk = canAsk
    }

    func ask(_ raw: String) {
        guard state.enabled, state.canAsk else { return }
        let code = Locale.preferredLanguages.first.flatMap { Locale(identifier: $0).language.languageCode?.identifier } ?? "en"
        let language = Locale(identifier: "en_US").localizedString(forLanguageCode: code) ?? "English"
        guard service.ask(raw.trimmingCharacters(in: .whitespacesAndNewlines), language: language) else { return }
        overlay.findQuery = ""
        onFind("", true)
    }

    func findQuote(messageID: UUID, index: Int) {
        guard state.enabled, state.canAsk else { return }
        service.findQuote(messageID: messageID, index: index)
    }

    var findsWhileTyping: Bool { !state.enabled || !state.inConversation }
    func reset() { service.clear() }

    func restoreFailedQuestion() {
        if case .failed = service.phase, overlay.findQuery.isEmpty { overlay.findQuery = service.current?.question ?? "" }
    }

    /// The existing debug action addresses a native completed citation, without a markup parser.
    func debugFindQuote(_ n: Int) {
        guard let message = service.messages.last else { return }
        findQuote(messageID: message.id, index: n - 1)
    }

    /// openbrowser://debug?askTone=<label>: the card's appearance (its own, as SwiftUI sees it), the question's
    /// colour on it with their contrast, and the Ask button's against its white text (#408).
    func toneReadout(_ label: String) -> String {
        let dark = view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let card = AskOnPageTone.card(dark: dark)
        let q = state.tone.question(dark: dark), b = state.tone.button
        func hex(_ c: AskOnPageTone.RGB) -> String {
            String(format: "#%02X%02X%02X", Int((c.r * 255).rounded()), Int((c.g * 255).rounded()), Int((c.b * 255).rounded()))
        }
        return String(format: "ask tone %@: card=%@ question=%@ contrast=%.1f button=%@ white=%.1f", label,
                      dark ? "dark" : "light", hex(q), AskOnPageTone.contrast(q, (card, card, card)),
                      hex(b), AskOnPageTone.contrast(b, (1, 1, 1)))
    }

    /// Counts/status only. Debug output must not retain real page/question/answer text.
    func readout(_ label: String) -> String {
        let messages = service.messages.count + (service.current == nil ? 0 : 1)
        guard let last = service.current ?? service.messages.last else {
            return "ask \(label): enabled=\(state.enabled) canAsk=\(state.canAsk) messages=0"
        }
        let quotes = last.answer?.quotes.count ?? 0
        let line = AskOnPagePrompt.fractionLine(last.fractionRead) ?? "-"
        let search = service.quoteNavigation.map { $0.status.rawValue } ?? ""
        // Quotes the page doesn't have, only when there are any (the locked ask-on-page lines end at height).
        let offPage = last.answer?.quotes.filter { $0.state == .notFound }.count ?? 0
        return "ask \(label): enabled=\(state.enabled) canAsk=\(state.canAsk) messages=\(messages) finished=\(last.answer?.isComplete == true) quotes=\(quotes) read=\(line) search=[\(search)] height=\(Int(state.height))"
            + (offPage > 0 ? " notOnPage=\(offPage)" : "")
    }
}

/// Arc uses a native field editor. Focus tokens select all once; ordinary updates preserve selection.
@MainActor
final class AskOnPageTextField: NSTextField, NSTextFieldDelegate {
    private let overlay: OverlayState
    private weak var controller: AskOnPageController?
    private var appliedFocusToken: Int?
    private var scheduledFocusToken: Int?

    init(overlay: OverlayState, controller: AskOnPageController?) {
        self.overlay = overlay; self.controller = controller
        super.init(frame: .zero)
        isBordered = false; isBezeled = false; drawsBackground = false
        focusRingType = .none; usesSingleLineMode = true
        cell?.wraps = false; cell?.isScrollable = true
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        delegate = self
        setAccessibilityIdentifier("askOnPageInput")
    }
    required init?(coder: NSCoder) { fatalError() }

    func update(query: String, placeholder: String, fontSize: CGFloat, focusToken: Int, visible: Bool) {
        if stringValue != query { stringValue = query }
        font = .systemFont(ofSize: fontSize, weight: .medium)
        placeholderString = placeholder
        setAccessibilityLabel(placeholder)
        if visible { requestFocus(token: focusToken) }
    }

    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); requestFocus(token: overlay.findFocusToken) }

    private func requestFocus(token: Int) {
        guard overlay.findVisible, appliedFocusToken != token, scheduledFocusToken != token else { return }
        scheduledFocusToken = token
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if self.scheduledFocusToken == token { self.scheduledFocusToken = nil }
            guard self.overlay.findVisible, self.overlay.findFocusToken == token,
                  self.controller?.state.enabled == true, !self.isHiddenOrHasHiddenAncestor,
                  let window = self.window else { return }
            var editor = self.currentEditor()
            if editor == nil || window.firstResponder !== editor {
                guard window.makeFirstResponder(self) else { return }
                editor = self.currentEditor()
            }
            guard let editor else { return }
            editor.selectAll(nil)
            self.appliedFocusToken = token
        }
    }

    func controlTextDidChange(_ obj: Notification) { overlay.findQuery = stringValue }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        performCommand(selector, modifiers: NSApp.currentEvent?.modifierFlags ?? [])
    }

    /// The native delegate supplies selectors and actual event modifiers; unrelated editor commands stay native.
    func performCommand(_ selector: Selector, modifiers: NSEvent.ModifierFlags) -> Bool {
        guard overlay.findVisible, let controller else { return false }
        let modifiers = modifiers.intersection([.shift, .control, .option, .command])
        switch selector {
        case #selector(NSResponder.moveDown(_:)) where modifiers.isEmpty:
            controller.onFind(overlay.findQuery, true)
        case #selector(NSResponder.moveUp(_:)) where modifiers.isEmpty:
            controller.onFind(overlay.findQuery, false)
        case #selector(NSResponder.insertNewline(_:)) where modifiers.isEmpty:
            controller.submit(shift: false)
        case #selector(NSResponder.insertNewline(_:)) where modifiers == .shift:
            controller.onFind(overlay.findQuery, false)
        case #selector(NSResponder.insertLineBreak(_:)) where modifiers == .shift,
             #selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)) where modifiers == .shift:
            controller.onFind(overlay.findQuery, false)
        case #selector(NSResponder.cancelOperation(_:)):
            controller.onClose()
        default: return false
        }
        return true
    }
}

/// The card's shadow: its panel's own in a panel, and drawn by its layer in the browser window, as the find bar's (FindBarView).
private final class AskOnPageContainer: NSView {
    private let shade = CardShadowLayer()

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if shade.superlayer == nil { layer?.insertSublayer(shade, at: 0) }
        shade.shows = window != nil && !(window is FindBarPanel)
    }

    override func layout() {
        super.layout()
        shade.fit(bounds, cornerRadius: AskOnPageMetrics.radius)
    }
}

/// Value inputs are captured during SwiftUI body evaluation, including explicit Cmd-F focus requests.
struct AskOnPageInput: NSViewRepresentable {
    let overlay: OverlayState
    weak var controller: AskOnPageController?
    let query: String
    let placeholder: String
    let fontSize: CGFloat
    let focusToken: Int
    let visible: Bool

    init(state: AskOnPageState, overlay: OverlayState, controller: AskOnPageController?) {
        self.overlay = overlay; self.controller = controller
        query = overlay.findQuery; focusToken = overlay.findFocusToken; visible = overlay.findVisible
        fontSize = state.inConversation ? 14 : 16
        placeholder = AskOnPagePolicy.placeholder(canAsk: state.canAsk, inConversation: state.inConversation)
    }
    func makeNSView(context: Context) -> AskOnPageTextField { AskOnPageTextField(overlay: overlay, controller: controller) }
    func updateNSView(_ field: AskOnPageTextField, context: Context) { update(field) }
    func update(_ field: AskOnPageTextField) {
        field.update(query: query, placeholder: placeholder, fontSize: fontSize, focusToken: focusToken, visible: visible)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: AskOnPageTextField, context: Context) -> CGSize? {
        CGSize(width: max(0, proposal.width ?? 0), height: ceil(nsView.intrinsicContentSize.height))
    }
}

// MARK: - The card

/// The conversation under the find bar's row. The row itself is FindBarView's: this view only leaves its room.
struct AskOnPageView: View {
    @Bindable var state: AskOnPageState
    weak var controller: AskOnPageController?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let spring: Animation? = reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.75, blendDuration: 0.1)
        return VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: AskOnPageMetrics.rowHeight)
            Group {
                if state.inConversation {
                    VStack(alignment: .leading, spacing: 0) {
                        Rectangle().fill(Color.primary.opacity(0.08)).frame(height: 1)
                        AskOnPageConversation(state: state, controller: controller)
                    }
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
            }
            // A new question springs in; the streaming answer doesn't animate. A spring on every
            // snapshot never settled and laid the whole text out on every frame (#417).
            .animation(spring, value: state.service.current?.id ?? state.service.messages.last?.id)
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { controller?.heightChanged($0) }
        .frame(maxHeight: .infinity, alignment: .top)
        .animation(reduceMotion ? nil : .easeOut(duration: AskOnPageBar.growDuration), value: state.inConversation)
        .transaction { if reduceMotion { $0.disablesAnimations = true } }
        .onChange(of: state.service.phase) { controller?.restoreFailedQuestion() }
        .onExitCommand { controller?.escape() }
    }
}

/// The questions and answers, scrolling past 450 pt, newest in view.
private struct AskOnPageConversation: View {
    @Bindable var state: AskOnPageState
    weak var controller: AskOnPageController?
    @State private var contentHeight: CGFloat = 0
    @State private var revealedQuestionID: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(state.service.messages) { message in
                        messageView(message, proxy: proxy)
                    }
                    if let message = state.service.current {
                        messageView(message, proxy: proxy)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollIndicators(.automatic)
            .frame(height: min(max(contentHeight, 1), state.conversationHeightLimit))
            .mask(fades)
        }
    }

    private func messageView(_ message: AskOnPageService.Message, proxy: ScrollViewProxy) -> some View {
        AskOnPageMessageView(message: message, state: state, controller: controller)
            .onGeometryChange(for: Bool.self) { $0.size.height > 0 } action: { laidOut in
                guard laidOut, revealedQuestionID != message.id,
                      message.id == (state.service.current?.id ?? state.service.messages.last?.id) else { return }
                revealedQuestionID = message.id
                if reduceMotion { proxy.scrollTo(message.id, anchor: .top) }
                else { withAnimation(.default) { proxy.scrollTo(message.id, anchor: .top) } }
            }
            .id(message.id)
    }

    /// Arc's fades where the conversation scrolls under its edges.
    private var fades: some View {
        let scrolls = contentHeight > state.conversationHeightLimit
        return LinearGradient(stops: scrolls ? [.init(color: .clear, location: 0), .init(color: .black, location: 0.04),
                                                .init(color: .black, location: 0.9), .init(color: .clear, location: 1)]
                                             : [.init(color: .black, location: 0), .init(color: .black, location: 1)],
                              startPoint: .top, endPoint: .bottom)
    }
}

private struct AskOnPageMessageView: View {
    let message: AskOnPageService.Message
    @Bindable var state: AskOnPageState
    weak var controller: AskOnPageController?
    @Environment(\.colorScheme) private var scheme
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(message.question).font(.body.bold()).foregroundStyle(Color(state.tone.question(dark: scheme == .dark)))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if let line = AskOnPagePrompt.fractionLine(message.fractionRead) {
                Text(line).font(.subheadline.bold()).foregroundStyle(.primary.opacity(0.5))
            } else if message.isPartialPage {
                Text(L10n.tr("This page was long, so I read part of it.")).font(.subheadline.bold()).foregroundStyle(.primary.opacity(0.5))
            }
            if message.olderMessagesHidden {
                Text(L10n.tr("[Older messages hidden]")).font(.subheadline).foregroundStyle(.secondary)
            }
            if let answer = message.answer {
                ForEach(Array(answer.quotes.enumerated()), id: \.offset) { index, quote in
                    AskOnPageQuote(quote: quote, finished: answer.isComplete,
                        status: state.service.quoteNavigation.flatMap { $0.messageID == message.id && $0.index == index ? $0.status : nil }) {
                        controller?.findQuote(messageID: message.id, index: index)
                    }
                }
                if answer.isComplete {
                    answerText(answer).font(.body).foregroundStyle(.primary.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                } else {
                    // While it streams, a line per Text: only the last one is laid out again (#417).
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(AskOnPage.lines(answer.text).enumerated()), id: \.offset) { _, line in
                            AskOnPageLine(text: line).equatable()
                        }
                    }
                }
            } else if state.service.isLoading {
                Text(L10n.tr("Loading Content")).font(.body).redacted(reason: .placeholder)
                    .opacity(reduceMotion ? 1 : (pulse ? 0.4 : 1))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: pulse)
                    .onAppear { pulse = !reduceMotion }
                    .onChange(of: reduceMotion) { pulse = !reduceMotion }
            }
            if state.service.current?.id == message.id, let failure = state.service.failureText {
                Text(failure).font(.body).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func answerText(_ answer: AskOnPage.Answer) -> Text {
        guard let emphasisRange = answer.emphasisRange,
              let range = Range(emphasisRange, in: answer.text) else { return Text(answer.text) }
        let prefix = Text(String(answer.text[..<range.lowerBound]))
        let emphasis = Text(String(answer.text[range])).bold()
        let suffix = Text(String(answer.text[range.upperBound...]))
        return Text("\(prefix)\(emphasis)\(suffix)")
    }
}

private struct AskOnPageLine: View, Equatable {
    let text: String

    var body: some View {
        Text(text).font(.body).foregroundStyle(.primary.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
    }
}

/// Literal native source text on the existing 2 pt rule; provisional/absent text cannot navigate.
private struct AskOnPageQuote: View {
    let quote: AskOnPage.Quote
    let finished: Bool
    let status: AskOnPageService.QuoteStatus?
    let find: () -> Void
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Rectangle().fill(Color.primary.opacity(0.1)).frame(width: 2)
            VStack(alignment: .leading, spacing: 0) {
                Text(quote.text).font(.body).foregroundStyle(.primary.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                if finished {
                    if quote.state == .notFound || status == .notFound {
                        HStack(spacing: 4) {
                            Image(systemName: "exclamationmark.triangle.fill")
                            Text(L10n.tr("Quote not found. Make sure it’s accurate!"))
                        }
                        .font(.system(size: 11, weight: .bold)).foregroundStyle(.red)
                        .padding(.top, 4)
                    } else if quote.state == .verified {
                        Button(action: find) {
                            HStack(spacing: 4) {
                                if status == .loading { ProgressView().controlSize(.mini) }
                                Text(L10n.tr("Find on Page"))
                                Image(systemName: "arrow.forward").offset(x: hovered && !reduceMotion ? 4 : 0)
                            }
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.primary.opacity(hovered ? 0.8 : 0.5))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                        .onHover { h in
                            if reduceMotion { hovered = h }
                            else { withAnimation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.2)) { hovered = h } }
                        }
                        .accessibilityIdentifier("askOnPageFindQuote")
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private extension Color {
    init(_ c: AskOnPageTone.RGB) { self.init(.sRGB, red: c.r, green: c.g, blue: c.b) }
}
