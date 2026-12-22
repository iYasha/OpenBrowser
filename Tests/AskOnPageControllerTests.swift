import AppKit
import SwiftUI
import Observation

/// Uses the production native card/controller, overlay and guided service without constructing a window.
@MainActor
enum AskOnPageControllerTests {
    static func run() async {
        await nativeInputFocusAndCommands()
        await nativeCardOwnsOneService()
        hostedCardReleasesItsOwner()
        hostedCardIgnoresTitleBarSafeArea()
    }

    // promise: #393
    private static func nativeInputFocusAndCommands() async {
        let overlay = OverlayState(), browsers = BrowserManager()
        let service = AskOnPageService(browsers: browsers, enabled: { true }, available: { true }, clock: ManualScheduler())
        let card = AskOnPageController(overlay: overlay, service: service)
        card.state.enabled = true; card.pageChanged(canAsk: true)
        overlay.findQuery = "Café 👩‍🔬"; overlay.findVisible = true
        // Ask on Page is the find bar itself (AskOnPageBar, UI audit C1): one field, the find bar's.
        let bar = FindBarView(overlay: overlay, onFind: { _, _ in preconditionFailure("an asking bar finds through its controller") },
                              onClose: { preconditionFailure("an asking bar closes through its controller") })
        bar.ask = card
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 32),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        bar.frame = window.contentView!.bounds
        window.contentView!.addSubview(bar)
        func turn() async { await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } } }
        func field() -> NSTextField { bar.subviews.compactMap { $0 as? NSTextField }.first { $0.isEditable }! }
        await turn()
        guard let editor = field().currentEditor() else { preconditionFailure("the offscreen native field must own its real field editor") }
        precondition(field().font?.pointSize == 13 && field().placeholderString == "Find or ask…",
                     "the asking bar's field is the find bar's 13 pt, with the exact placeholder")
        let all = NSRange(location: 0, length: (overlay.findQuery as NSString).length)
        precondition(editor.selectedRange == all, "opening/Cmd-F selects the entire real field editor, including Unicode")
        editor.selectedRange = NSRange(location: 1, length: 0)
        overlay.findMatchCount = 1; await turn()
        precondition(editor.selectedRange == NSRange(location: 1, length: 0), "ordinary query/style updates cannot reselect or steal focus")
        overlay.findFocusToken += 1; await turn()
        precondition(editor.selectedRange == all, "a new Cmd-F focus token selects all even when already editing")
        editor.selectedRange = NSRange(location: 2, length: 0)
        overlay.findFocusToken += 1; overlay.findVisible = false
        await turn()
        precondition(window.firstResponder !== field().currentEditor() || editor.selectedRange != all,
                     "a closed bar rejects a stale Cmd-F's focus")
        overlay.findVisible = true; await turn()
        var searches: [(String, Bool)] = [], zero = false, closed = false
        card.canAskFromFind = { _, _ in zero }
        card.onFind = { searches.append(($0, $1)) }
        card.onClose = { closed = true; overlay.findVisible = false; card.reset() }
        let actions: [(Selector, NSEvent.ModifierFlags, Bool)] = [
            (#selector(NSResponder.moveDown(_:)), [], true), (#selector(NSResponder.moveUp(_:)), [], false),
            (#selector(NSResponder.insertNewline(_:)), [], true), (#selector(NSResponder.insertNewline(_:)), .shift, false),
            (#selector(NSResponder.insertLineBreak(_:)), .shift, false),
            (#selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)), .shift, false)]
        for (selector, flags, forward) in actions {
            let count = searches.count
            precondition(bar.performCommand(selector, modifiers: flags), "the native editor must consume the supported command")
            precondition(searches.count == count + 1 && searches.last?.0 == overlay.findQuery && searches.last?.1 == forward,
                         "arrows/Return/Shift-Return route exactly once to the correct ordinary Find direction")
            precondition(service.current == nil, "pending Find keyboard commands must not invent an Ask turn")
        }
        overlay.findQuery = ""
        let blankCount = searches.count
        precondition(bar.performCommand(#selector(NSResponder.insertNewline(_:)), modifiers: .shift)
                     && searches.count == blankCount + 1 && searches.last?.1 == false,
                     "Shift-Return takes the same previous-Find path as Up, including empty input")
        overlay.findQuery = "Café 👩‍🔬"
        precondition(!bar.performCommand(#selector(NSResponder.insertTab(_:)), modifiers: [])
                     && !bar.performCommand(#selector(NSResponder.insertNewline(_:)), modifiers: .command),
                     "unrelated editor commands retain native AppKit handling")
        field().stringValue = "An exact new query"
        overlay.findMatchCount = 0
        bar.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: field()))
        precondition(overlay.findQuery == field().stringValue && overlay.findMatchCount == nil,
                     "native text changes synchronously invalidate old match authority through the real overlay")
        // Pending: the bar stays the find bar, 300 wide, with no pill.
        await turn()
        precondition(card.state.barWidth == AskOnPageBar.findWidth && !bar.partsReadout.hasPrefix("ask"),
                     "until the page's final none the bar is the find bar: \(bar.partsReadout)")
        // The page's final none: Return would ask, so the bar grows to 400 and shows the pill (AskOnPageBar).
        zero = true; overlay.findMatchCount = 0; overlay.findFinal = true
        await turn()
        precondition(card.state.barWidth == AskOnPageBar.askWidth && bar.partsReadout.hasPrefix("ask arrows=none"),
                     "words the page doesn't have widen the bar and put Ask in NOT FOUND's place: \(bar.partsReadout)")
        // A letter more starts a new search: the bar stays grown until the page answers it, not the find bar in between.
        zero = false; overlay.findQuery = "An exact new query?"
        await turn()
        precondition(card.state.barWidth == AskOnPageBar.askWidth && bar.partsReadout.hasPrefix("ask"),
                     "typing on keeps the grown bar while the page searches: \(bar.partsReadout)")
        zero = true; overlay.findMatchCount = 0; overlay.findFinal = true
        // Esc with the words still there takes them away, back to the find bar, and keeps it open.
        precondition(bar.performCommand(#selector(NSResponder.cancelOperation(_:)), modifiers: []), "Escape is handled")
        precondition(overlay.findQuery.isEmpty && !closed && overlay.findVisible, "Escape first folds the grown bar back to find")
        await turn()
        precondition(card.state.barWidth == AskOnPageBar.findWidth, "and the bar goes back to the find bar's width")
        overlay.findQuery = "An exact new query"; overlay.findMatchCount = 0; overlay.findFinal = true
        precondition(bar.performCommand(#selector(NSResponder.insertNewline(_:)), modifiers: []), "Return is handled")
        precondition(service.current?.question == "An exact new query" && overlay.findQuery.isEmpty,
                     "only proven current zero allows native Return to start the existing service")
        await turn()
        precondition(field().font?.pointSize == 13 && field().placeholderString == "Ask a question…",
                     "conversation input stays the find bar's 13 pt with the exact placeholder")
        precondition(card.state.barWidth == AskOnPageBar.askWidth, "a conversation keeps the bar grown")
        // Esc in a conversation ends it and leaves the find bar open; Esc again closes it, as the find bar's.
        let findsBefore = searches.count
        precondition(bar.performCommand(#selector(NSResponder.cancelOperation(_:)), modifiers: []), "Escape is handled")
        precondition(!closed && service.current == nil && service.messages.isEmpty && searches.count == findsBefore,
                     "Escape ends the conversation first, with nothing to find in an empty field")
        precondition(bar.performCommand(#selector(NSResponder.cancelOperation(_:)), modifiers: []), "Escape is handled")
        precondition(closed, "Escape on the find bar uses existing close/reset ownership")
        precondition(!bar.performCommand(#selector(NSResponder.moveDown(_:)), modifiers: []), "hidden input cannot issue Find")
        print("Ask native input: real offscreen editor, select-all/caret/stale focus, keyboard, growth and service checks passed")
    }

    // promise: #393
    private static func nativeCardOwnsOneService() async {
        let browsers = BrowserManager(), overlay = OverlayState(), gate = Gate()
        let page = AskOnPagePrompt.Page(url: "https://example.test", title: "Fixture",
            text: "The museum opens at 09:30. A literal <excerpt> is visible & unchanged.")
        let service = AskOnPageService(browsers: browsers, enabled: { true }, available: { true },
            clock: ManualScheduler(), countTokens: { ($0.utf8.count + $1.utf8.count + 3) / 4 }, generate: gate.stream)
        let card = AskOnPageController(overlay: overlay, service: service)
        card.state.enabled = true
        card.pageChanged(canAsk: true)
        var provenZero = false
        card.canAskFromFind = { _, _ in provenZero }
        overlay.findQuery = "When does it open?"
        card.submit(shift: false)
        precondition(service.current == nil && !card.state.inConversation,
                     "Pending multiword Find cannot create an Ask turn")
        provenZero = true
        card.submit(shift: true)
        precondition(service.current == nil, "Shift-Return cannot ask, even with final zero")
        card.submit(shift: false)
        precondition(service.current?.question == "When does it open?" && overlay.findQuery.isEmpty && card.state.inConversation,
                     "The card must use its one service's current request and clear accepted input")
        overlay.findQuery = "A second question"
        card.ask(overlay.findQuery)
        precondition(service.current?.question == "When does it open?" && overlay.findQuery == "A second question",
                     "An overlapping submission cannot replace the service request or erase input")
        browsers.reply(page)
        await gate.started()
        gate.update?(.init(excerpts: ["The museum"], answer: "It opens"))
        precondition(service.current?.answer?.quotes.first?.state == .unverified && service.messages.isEmpty,
                     "The card observes native provisional fields rather than copied raw replies")
        gate.finish(.init(excerpts: ["The museum opens at 09:30."], answer: "It opens at 09:30.", keyAnswer: "09:30"))
        await settled(service)
        precondition(service.messages.count == 1 && service.current == nil && card.state.inConversation,
                     "A complete native answer is the same visible conversation owned by the service")
        let message = service.messages[0]
        card.findQuote(messageID: message.id, index: 0)
        precondition(browsers.quoteText == "The museum opens at 09:30." && overlay.findQuery == "A second question"
                     && service.messages.count == 1,
                     "Quote navigation preserves literal punctuation, ordinary input and conversation")
        precondition(card.readout("quote").contains("search=[loading]") && service.quoteNavigation?.request.matchCase == true,
                     "An accepted current quote has its own loading status before any native Find count")
        let completeQuote = browsers.quotePending!
        completeQuote(true)
        precondition(card.readout("quote").contains("search=[found]"), "Only the exact completed DOM operation marks a quote found")
        card.findQuote(messageID: message.id, index: 0)
        let retiredQuote = browsers.quotePending!
        card.findQuote(messageID: message.id, index: 0)
        retiredQuote(true)
        precondition(service.quoteNavigation?.status == .loading, "a retired same-text quote cannot complete a newer quote generation")
        browsers.quotePending?(false)
        precondition(card.readout("quote").contains("search=[notFound]"), "an exact completed not-found operation has its own status")
        card.reset()
        retiredQuote(true)
        precondition(service.quoteNavigation == nil && service.messages.isEmpty, "A retired quote completion cannot restore status or dialogue")
        // Reconstruct the original completed conversation for the remaining lifecycle checks.
        card.ask("What time does it open?")
        browsers.reply(page)
        await gate.started()
        gate.finish(.init(excerpts: ["The museum opens at 09:30."], answer: "It opens at 09:30."))
        await settled(service)
        card.findQuote(messageID: service.messages[0].id, index: -1)
        precondition(service.messages.count == 1, "An invalid quote action cannot replace native history")
        card.reset()
        precondition(service.messages.isEmpty && service.current == nil && !card.state.inConversation,
                     "The card reset must synchronously clear its service rather than a copied UI array")
        card.ask("A late request")
        browsers.reply(page)
        await gate.started()
        browsers.context = AskOnPageContext()
        card.pageChanged(canAsk: true)
        gate.finish(.init(excerpts: [], answer: "An obsolete answer"))
        await Task.yield()
        precondition(service.current == nil && service.messages.isEmpty && !card.state.inConversation,
                     "A page ownership change cannot revive a late guided answer in the reused card")
        print("Ask on Page controller: native current/history, pending/shift Return, quote and reset checks passed")
    }

    // promise: #393
    private static func hostedCardReleasesItsOwner() {
        weak var weakService: AskOnPageService?
        weak var weakCard: AskOnPageController?
        autoreleasepool {
            let browsers = BrowserManager()
            let service = AskOnPageService(browsers: browsers, enabled: { true }, available: { true })
            weakService = service
            var card: AskOnPageController? = AskOnPageController(overlay: OverlayState(), service: service)
            weakCard = card
            let hostedView = card!.view
            precondition(hostedView is NSHostingView<AskOnPageView>, "The conversation is a native hosting view under the find bar's row")
            card = nil
            precondition(weakCard == nil, "The hosting tree cannot retain the window controller's conversation owner")
        }
        precondition(weakService == nil, "Discarding the card releases its service and page text")
    }

    // promise: #2398
    private static func hostedCardIgnoresTitleBarSafeArea() {
        let overlay = OverlayState(), browsers = BrowserManager()
        let service = AskOnPageService(browsers: browsers, enabled: { true }, available: { true }, clock: ManualScheduler())
        let card = AskOnPageController(overlay: overlay, service: service)
        card.state.enabled = true
        card.pageChanged(canAsk: true)
        overlay.findVisible = true
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 800, height: 600),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        window.contentView = root
        // The shared find bar owns the text field. Its conversation is hosted underneath.
        let view = FindBarView(overlay: overlay, onFind: { _, _ in }, onClose: {})
        view.ask = card
        func layoutAndTopMargin() -> CGFloat {
            window.layoutIfNeeded()
            view.layoutSubtreeIfNeeded()
            guard let field = view.subviews.compactMap({ $0 as? NSTextField }).first(where: { $0.isEditable }),
                  let host = card.view as? NSHostingView<AskOnPageView>,
                  host.superview === view, host.safeAreaRegions.isEmpty else {
                preconditionFailure("expected the shared field above a conversation ignoring the title bar")
            }
            return view.bounds.maxY - view.convert(field.bounds, from: field).maxY
        }
        // Baseline clear of the window's title-bar safe area.
        view.frame = NSRect(x: 380, y: 200, width: 400, height: 48)
        root.addSubview(view)
        let baselineTop = layoutAndTopMargin()
        // Move the card 20 pt below the window's top edge, overlapping the full-size content view's title-bar safe area.
        view.frame = NSRect(x: 380, y: root.bounds.height - 20 - 48, width: 400, height: 48)
        let overlapTop = layoutAndTopMargin()
        precondition(root.safeAreaInsets.top > 20,
                     "full-size content window should report a title-bar safe area exceeding the card's 20 pt top inset, got \(root.safeAreaInsets.top)")
        precondition(abs(overlapTop - baselineTop) < 0.5,
                     "title-bar safe area shifted the card's content down (baseline=\(baselineTop), overlap=\(overlapTop))")
        print("Ask on Page safe area: card ignores title-bar inset (baseline=\(baselineTop), overlap=\(overlapTop))")
    }

    private static func settled(_ service: AskOnPageService) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            @MainActor func track() {
                if !service.isLoading { done.resume(); return }
                withObservationTracking { _ = service.isLoading } onChange: { Task { @MainActor in track() } }
            }
            track()
        }
    }

    private final class Gate {
        var update: (@MainActor (AskOnPage.Draft) -> Void)?
        var completion: CheckedContinuation<AskOnPage.Draft, Error>?
        var waiting: CheckedContinuation<Void, Never>?
        func stream(_ fitted: AskOnPagePrompt.Fitted, update: @escaping @MainActor (AskOnPage.Draft) -> Void) async throws -> AskOnPage.Draft {
            self.update = update
            return try await withCheckedThrowingContinuation { done in
                completion = done
                waiting?.resume(); waiting = nil
            }
        }
        func started() async {
            if completion != nil { return }
            await withCheckedContinuation { waiting = $0 }
        }
        func finish(_ draft: AskOnPage.Draft) { let done = completion; completion = nil; done?.resume(returning: draft) }
    }
}
