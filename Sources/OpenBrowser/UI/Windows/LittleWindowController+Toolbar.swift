import AppKit
import OpenBrowserCEF
import SwiftUI

/// The window's floating toolbar (Peek's too) and the command bar it opens, as Arc's Little Arc does.
/// Split from LittleWindowController.swift so that an edit compiles this part, not all of it (docs/development.md).
extension LittleWindowController {
    // MARK: Floating toolbar (GitHub #435, a Peek's #493)

    func stopBarLook() {
        barLook?.invalidate()
        barLook = nil
    }

    /// Settings ▸ Links' switch for this kind of window, followed while the window is open: the Little
    /// Window's, or a Peek's own (#493).
    func observeBarSetting() {
        let peek = isPeek
        observeChanges(of: { [weak self] in
            self.map { peek ? $0.store.settings.autoHidePeekToolbar : $0.store.settings.autoHideLittleWindowToolbar } ?? false
        }) { [weak self] _ in
            self?.syncPeekBar()
            self?.syncFloatingBar()
        }
        // Where the address is (#648): with it in the sidebar the card has no bar, and the field follows the Peek.
        guard peek else { return }
        observeChanges(of: { [weak self] in self?.store.settings.showToolbar ?? false }) { [weak self] _ in
            self?.syncPeekBar()
            self?.syncFloatingBar()
            self?.peekParent?.syncPeekAddress()
        }
    }

    /// A Peek's card has its own bar with the address in the toolbar, or with #493's switch on; with the
    /// address in the sidebar the sidebar's field stands for it (PeekAddress, #648). An easel never has one.
    func syncPeekBar() {
        guard isPeek else { return }
        let hides = !PeekAddress.cardHasBar(showToolbar: store.settings.showToolbar, autoHidePeekToolbar: store.settings.autoHidePeekToolbar,
                                            easel: browser is EaselBrowser)
        if shell.hidesBar != hides { shell.hidesBar = hides }
    }

    /// Whether the bar floats over the page now: the switch is on and the page is this window's own view.
    func syncFloatingBar() {
        let devToolsOpen = devToolsView != nil, pageInOwnWindow = browser?.hostWindow != nil
        let floats = isPeek
            ? ToolbarAutoHide.peekFloats(enabled: store.settings.autoHidePeekToolbar, hasBar: !shell.hidesBar, pageFullscreen: pageFullscreen,
                                         devToolsOpen: devToolsOpen, pageInOwnWindow: pageInOwnWindow)
            : ToolbarAutoHide.littleWindowFloats(enabled: store.settings.autoHideLittleWindowToolbar, card: isCard, peek: false,
                                                 pageFullscreen: pageFullscreen, devToolsOpen: devToolsOpen, pageInOwnWindow: pageInOwnWindow)
        guard shell.floatsBar != floats else { return }
        barTracker.reset()
        stopBarLook()
        shell.floatsBar = floats
        syncTrafficLights(animated: false)
        syncBarFocusWatch()
    }

    /// Follows the keyboard focus of the window the bar is drawn in: a Peek's card moves into the browser window after its
    /// bar is set up (PeekInWindow.swift).
    func syncBarFocusWatch() {
        guard shell.floatsBar, let window else {
            barFocusWatch = nil
            return
        }
        if barFocusWatch == nil || barFocusWindow !== window.drawnIn {
            barFocusWindow = window.drawnIn
            barFocusWatch = window.drawnIn.observe(\.firstResponder) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.barFocusChanged() }
            }
        }
        barFocusChanged()
    }

    /// Whether one of the floating bar's buttons has the keyboard focus.
    private var barHasFocus: Bool {
        guard shell.floatsBar, let view = window?.firstResponder as? NSView else { return false }
        return view.isDescendant(of: shell.toolbarHost)
    }

    /// The focus came to the floating bar (out at once) or left it (the usual wait, then away). The window
    /// reports one change more than once: only a change of focus counts, or a report that changed nothing
    /// would call off the look the tracker asked for.
    private func barFocusChanged() {
        let inBar = barHasFocus
        guard shell.floatsBar, inBar != barTracker.focused else { return }
        apply(barTracker.focus(inBar, at: ProcessInfo.processInfo.systemUptime))
    }

    /// The shell saw the pointer move over the window (nil: it left). The page is a view in the
    /// window, so the shell's tracking area sees the pointer over the page too, whether OpenBrowser is active
    /// or not: a Little Window over another app brings its bar out as well. A Peek's window is its card.
    func barPointerMoved(to p: NSPoint?) {
        guard shell.floatsBar else { return }
        sampleBar(at: p ?? pointerInShell)
    }

    /// Something that held the bar out closed (the "Open in" list, the command bar): one more look,
    /// since the pointer may be away by now without moving again.
    func barHoldEnded() {
        guard shell.floatsBar, barTracker.shown else { return }
        sampleBar(at: pointerInShell)
    }

    private var pointerInShell: NSPoint {
        guard let window else { return .zero }
        return shell.convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
    }

    /// The bar's height: Little Arc's strip, or a Peek card's own 32 pt bar.
    private var floatingBarHeight: CGFloat { isPeek ? PeekLayout.barHeight : LittleMetrics.barHeight }

    private func sampleBar(at p: NSPoint) {
        let where_ = ToolbarAutoHide.classify(p, card: shell.page.frame, container: shell.bounds, barHeight: floatingBarHeight,
                                              shown: barTracker.shown)
        apply(barTracker.sample(where_, held: barHeld, at: ProcessInfo.processInfo.systemUptime))
    }

    /// A button held down (a drag begun on the bar), the "Open in" list or the command bar keeps the bar out.
    private var barHeld: Bool {
        barTracker.shown && (NSEvent.pressedMouseButtons != 0 || state.popupOpen || commandBar.isOpen)
    }

    /// The bar shows what the tracker says; `due` is when the tracker wants another look.
    private func apply(_ due: TimeInterval?, animated: Bool = true) {
        let wasOut = shell.barRevealed
        shell.setBarRevealed(barTracker.shown, animated: animated)
        if wasOut != shell.barRevealed {
            syncTrafficLights(animated: animated)
            finder.refit()
        }
        stopBarLook()
        guard let due else { return }
        barLook = Timer.scheduledTimer(withTimeInterval: max(0, due - ProcessInfo.processInfo.systemUptime), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.shell.floatsBar else { return }
                self.apply(self.barTracker.tick(held: self.barHeld, at: ProcessInfo.processInfo.systemUptime))
            }
        }
    }

    /// The traffic lights sit in the bar: they go with it and come back with it.
    private func syncTrafficLights(animated: Bool) {
        guard let window, !isPeek, !isCard else { return }
        let shown = !shell.barAway
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0) }
        guard animated else {
            for b in buttons { b.isHidden = !shown; b.alphaValue = 1 }
            return
        }
        if shown { for b in buttons { b.alphaValue = 0; b.isHidden = false } }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = shown ? ToolbarAutoHide.revealDuration : ToolbarAutoHide.hideDuration
            for b in buttons { b.animator().alphaValue = shown ? 1 : 0 }
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.shell.barAway == !shown else { return }
                for b in buttons { b.isHidden = !shown; b.alphaValue = 1 }
            }
        })
    }

    /// For `openbrowser://debug?littleToolbar=…`: `out` and `in` put the floating bar there, `at:x,y` (from the
    /// window's top left) says what a pointer there is to the bar; anything else is a label. Each logs
    /// the command and where the bar and the page are.
    func debugToolbar(_ command: String) {
        switch command {
        case "out":
            barTracker.bringOut()
            apply(nil, animated: false)
        case "in":
            barTracker.reset()
            apply(nil, animated: false)
        // The keyboard focus on the bar's leftmost button that takes it, as Tab puts it there with Full
        // Keyboard Access (a Peek's bar), and away from the bar again.
        case "focus":
            func buttons(in v: NSView) -> [NSView] {
                v.subviews.flatMap { ($0 is ToolbarGlyphButton || $0 is ToolbarURLButton) ? [$0] : buttons(in: $0) }
            }
            let first = buttons(in: shell.toolbarHost).filter { !$0.isHiddenOrHasHiddenAncestor && $0.acceptsFirstResponder }
                .min { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
            if let first { window?.makeFirstResponder(first) }
        case "blur": window?.makeFirstResponder(nil)
        // A click on "Open in <space>" (not its ⌄), through the bar's own mouseUp, as a pointer's would (#852).
        case "clickOpen":
            let clicked = strip?.debugClick("open") ?? false
            OpenBrowserLog.note("littleToolbar clickOpen: \(clicked ? "clicked" : "no button")")
            return
        // One pointer sample from the page's bottom left, as when the pointer has left the bar: the real
        // pointer of a background copy can be anywhere, the bar included.
        case "away": sampleBar(at: NSPoint(x: shell.page.frame.minX + 1, y: shell.page.frame.minY + 1))
        default: break
        }
        shell.layoutSubtreeIfNeeded()
        let line: String
        if command.hasPrefix("at:"), let window {
            let g = command.dropFirst(3).split(separator: ",").compactMap { Double($0) }
            // Through the screen, as `pointerInShell`: a Peek's card can be drawn in the browser window (PeekInWindow.swift).
            let p = g.count == 2 ? shell.convert(window.convertPoint(fromScreen: NSPoint(x: window.frame.minX + g[0], y: window.frame.maxY - g[1])),
                                                 from: nil) : .zero
            let where_ = ToolbarAutoHide.classify(p, card: shell.page.frame, container: shell.bounds, barHeight: floatingBarHeight,
                                                  shown: barTracker.shown)
            line = "littleToolbar \(command): \(where_) out=\(barTracker.shown ? 1 : 0)"
        } else {
            let page = shell.page.frame
            line = "littleToolbar \(command): floats=\(shell.floatsBar ? 1 : 0) out=\(barTracker.shown ? 1 : 0) "
                + "pageTop=\(Int(shell.bounds.maxY - page.maxY)) page=\(Int(page.height))/\(Int(shell.bounds.height)) "
                + "barHidden=\(shell.barInSight ? 0 : 1) "
                + "lights=\(window?.standardWindowButton(.closeButton)?.isHidden == false ? 1 : 0) focus=\(barHasFocus ? 1 : 0)"
        }
        OpenBrowserLog.note(line)
    }

    /// For openbrowser://debug?littleShown: whether the window is the card, its size, how far its
    /// top-right corner is from its screen's visible area's (#337), and the size it had as `show` ordered it in with the
    /// scale the window server drew it at then.
    var debugCard: String {
        guard let window else { return "card=-" }
        let f = window.frame, vf = (window.screen ?? placementScreen).visibleFrame
        return String(format: "card=%d size=%.0fx%.0f corner=%.0f,%.0f strip=%d lights=%d opened=%@", isCard ? 1 : 0, f.width, f.height,
                      vf.maxX - f.maxX, vf.maxY - f.maxY, shell.hidesBar ? 0 : 1,
                      window.standardWindowButton(.closeButton)?.isHidden == false ? 1 : 0,
                      opened.map { String(format: "%.0fx%.0f@%.0f%%", $0.size.width, $0.size.height, $0.scale * 100) } ?? "-")
    }

    /// For openbrowser://debug?devToolsShown: the page's DevTools as they are on screen, read from Chromium's
    /// windows. `docked`: their window hangs on this one and covers the page area, with the page's
    /// own window inside it and smaller (the frontend's split). `pageFills`: the page has the whole
    /// area (#348).
    var debugDevTools: String {
        guard let window else { return "peek=\(isPeek ? 1 : 0) open=-" }
        let area = window.convertToScreen(shell.convert(shell.page.frame, to: nil))
        func same(_ a: NSRect, _ b: NSRect) -> Bool {
            abs(a.minX - b.minX) < 1 && abs(a.minY - b.minY) < 1 && abs(a.width - b.width) < 1 && abs(a.height - b.height) < 1
        }
        // The page's Chrome window (Chrome-style hosting), else its view in this window (the Chromium engine).
        let page: NSRect = {
            if let host = browser?.hostWindow { return host.hangs(on: window) ? host.frame : .zero }
            guard let view = browser?.containerView, window.holds(view), !view.isHiddenOrHasHiddenAncestor else { return .zero }
            return window.convertToScreen(view.convert(view.bounds, to: nil))
        }()
        var out = "peek=\(isPeek ? 1 : 0) parked=\(isParked ? 1 : 0) open=\(browser?.hasDevTools == true ? 1 : 0)"
        if let dev = browser?.devToolsWindow {
            let split = area.insetBy(dx: -1, dy: -1).contains(page) && (page.width < area.width - 1 || page.height < area.height - 1)
            // Over the area with the page in its hole: Chrome's docked frontend in a window of its own (a Chrome-style
            // page), or in this window's card under the page's view (the engine, EmbeddedDevTools).
            let holder = EmbeddedDevTools.holder(of: dev).flatMap { window.holds($0) ? $0 : nil }
            let frame = holder.map { window.convertToScreen($0.convert($0.bounds, to: nil)) } ?? dev.frame
            let attached = holder != nil || dev.hangs(on: window)
            let shown = holder.map { !$0.isHiddenOrHasHiddenAncestor && window.isVisible && window.alphaValue > 0 }
                ?? (dev.isVisible && dev.alphaValue > 0 && dev.contentView?.isHidden == false)
            out += " docked=\(attached && same(frame, area) && split ? 1 : 0)"
                + " shown=\(shown ? 1 : 0)"
                + String(format: " size=%.0fx%.0f", frame.width, frame.height)
        }
        // focus=devtools: the docked frontend is this window's first responder; panel=: the panel it last said it shows.
        let responder = window.firstResponder as? NSView
        let holder = EmbeddedDevTools.holder(of: browser?.devToolsWindow).flatMap { window.holds($0) ? $0 : nil }
        let focus = holder.flatMap { h in responder.map { $0.isDescendant(of: h) } } == true ? "devtools"
            : browser.flatMap { b in responder.map { $0.isDescendant(of: b.containerView) } } == true ? "page" : "other"
        return out + " pageFills=\(same(page, area) ? 1 : 0)" + String(format: " area=%.0fx%.0f", area.width, area.height)
            + " focus=\(focus) panel=\(devTools.panel ?? "-")"
    }

    /// openbrowser://debug?littleCard=<step>: `go:<typed>` is Return on what was typed in the card's bar,
    /// `close` is Esc (#337).
    func debugCardStep(_ step: String) {
        if step == "close" { commandBar.close(); return }
        if step.hasPrefix("go:") { handleCommit(nil, typed: String(step.dropFirst(3)), mode: .newTab) }
    }

    /// Arc's Little Arc grows out of the pointer: at its final frame from the start, drawn scaled by the window server
    /// from 17 % on a spring (OpenBrowserCore LittleWindowGrowth), no fade.
    func show(fromOtherApp: Bool = false) {
        guard let window else { return }
        browsersBehind.putBack(clickedIfKey: false)
        if isCard {
            // Arc's card is on screen at its size from its first frame (98 % of it, settling within
            // 100 ms), the bar already in it.
            window.makeKeyAndOrderFront(nil)
            opened = (window.frame.size, 1)
            rejoinPage()
            NSApp.activate(ignoringOtherApps: true)
            openCommandBar()
            putBrowserWindowsBackOnceShown()
            return
        }
        let grower = ReduceMotion.isOn ? nil : LittleWindowGrower(window: window, pointer: NSEvent.mouseLocation)
        // A Chrome page window is a window of its own, which the growing one's transform doesn't draw smaller: it
        // waits until the end.
        let host = grower == nil ? nil : browser?.hostWindow.flatMap { $0.parent === window ? $0 : nil }
        host?.alphaValue = 0   // orderOut would detach the child
        window.makeKeyAndOrderFront(nil)
        opened = (window.frame.size, grower?.shrink() == true ? LittleWindowGrowth.firstScale : 1)
        rejoinPage()
        // The panel can take the keys over the sender without pulling its Space to a desktop.
        let sender = fromOtherApp ? focusReturn.app.flatMap { NSRunningApplication(processIdentifier: $0) } : nil
        let sharedSpace = sender.flatMap { WindowSpaces.sharedSpace(of: window, with: $0.processIdentifier) }
        let opening = LittleWindowActivation.opening(
            fromOtherApp: fromOtherApp, sharedSpace: sharedSpace,
            browserInFront: NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier)
        focusOnFirstCommit = opening != .activateBrowser
        if opening == .yieldToSender, let sender {
            yieldingTo = sender.processIdentifier
            NSApp.yieldActivation(to: sender)
            if !sender.activate(from: .current, options: []) { yieldingTo = nil }
        } else if opening == .activateBrowser {
            NSApp.activate(ignoringOtherApps: true)
        }
        grower?.grow()
        host?.alphaValue = 1
        // A popup host has no URL until Chromium navigates it, but it is a page
        // all the same: the command bar would cover a sign-in popup.
        if hasPage || isPopupHost { focusPage() } else { openCommandBar() }
        putBrowserWindowsBackOnceShown()
        cameUp()
    }

    // MARK: Address (the browser window's settings decide what a click on it does; Arc's opens the command bar)

    /// The strip, nil in a Peek, which has a card's bar.
    private var strip: LittleToolbarView? { shell.toolbarHost as? LittleToolbarView }

    /// A click on the strip's address.
    func editAddress() {
        let settings = store.settings
        switch SidebarAddressEdit.toolbarClick(developer: false, editInPlace: settings.editAddressInPlace,
                                               suggestionsUnder: settings.suggestionsUnderToolbarAddress, hasTab: hasPage) {
        case .editInPlace:
            clearForAddress()
            strip?.beginEditingAddress()
        case .commandBarEditURL, .commandBarNewTab: openCommandBar()
        }
    }

    /// Return in the address edited in place: this window loads it, as from the command bar.
    func commitAddress(_ typed: String) {
        let hosts = store.typedHosts(profile: state.profileID)
        guard case .load(let url) = SidebarAddressEdit.commit(typed: typed, currentURL: currentURL, pinned: false, typedHosts: hosts,
                                                              searchURL: commandBar.engine.searchURL) else { return }
        load(url, typed: typed, address: store.isAddress(typed, profile: state.profileID))
    }

    /// The address is no longer edited in place: with nothing else in this window given the keys, the page has them again,
    /// or will once the window does.
    func addressEditEnded() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window, window.isVisible, window.firstResponder === window else { return }
            if window.isKeyWindow {
                self.focusPage()
            } else if let page = self.browser?.containerView, window.holds(page), let render = EmbeddedPages.renderView(in: page) {
                window.makeFirstResponder(render)
            }
        }
    }

    /// What hangs from the strip goes before its address is edited, in place or in the command bar.
    private func clearForAddress() {
        tooltipTimer?.invalidate(); hideTooltip()
        closeCapture()
        closePopup()
    }

    /// ↻ and ✕, the strip's and a Peek's bar's.
    func reloadOrStop() {
        guard let browser else { return }
        if browser.showsPageLoading { browser.stopLoading() } else { browser.reload() }
    }

    // MARK: Command bar

    /// The strip's address as the command bar opens over it, nil where the bar opens in the window: "Show suggestions under
    /// the toolbar’s address" is off, there is no page, or the strip isn't on screen (ToolbarAddressPanel).
    private var addressForCommandBar: (pill: NSRect, input: CommandBarDeveloperInput)? {
        let address = !isPeek && !isCard && shell.barInSight ? strip?.addressBarOnScreen : nil
        return ToolbarAddressPanel.opens(editingURL: hasPage, barShown: address != nil, developer: false,
                                         enabled: store.settings.suggestionsUnderToolbarAddress) ? address : nil
    }

    func openCommandBar() {
        guard let window else { return }
        clearForAddress()
        let prefill = hasPage ? currentURL : nil
        // Suggestions come from the normal profile even when an incognito window was in front.
        app.useNormalWindow()
        commandBar.theme = store.focusedSpace.theme.shown
        commandBar.focusedSpaceID = store.focusedSpaceID
        commandBar.spaceShown = isPeek ? nil : state.targetSpaceID
        commandBar.window = isPeek ? .peek : .littleWindow
        commandBar.developer = addressForCommandBar?.input
        commandBar.open(mode: hasPage ? .editURL : .newTab, prefill: prefill)
        commandBar.attached = false
        commandBar.panelWidth = isCard ? window.frame.width - 2 * LittleMetrics.edgeInset
            : min(LittleMetrics.commandBarWidth, window.frame.width - 40)
        // Little Arc's palette is dark whatever macOS uses, the card's bar with it.
        commandPanel.appearance = isCard ? NSAppearance(named: .darkAqua) : nil
        commandHost.applyBeforeShowing()
        positionCommandPanel()
        if commandPanel.parent == nil { window.addChildWindow(commandPanel, ordered: .above) }
        commandBarOpenedAt = Date()
        commandPanel.makeKeyAndOrderFront(nil)
        observeCommandBar()
    }

    private func observeCommandBar() {
        guard !commandObserving else { return }
        commandObserving = true
        withObservationTracking {
            _ = commandBar.rowPlaces
            _ = commandBar.extraHeight
            _ = commandBar.isOpen
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.commandObserving = false
                guard let self, self.commandBar.isOpen else { return }
                self.positionCommandPanel()
                self.observeCommandBar()
            }
        }
    }

    /// Arc puts the bar's top a third of the way down the window; in the card it is the window, inside
    /// its rim, down to its rows. Over the strip's address its top left is the pill's.
    func positionCommandPanel() {
        guard let window else { return }
        if commandBar.developer != nil, let pill = strip?.addressBarOnScreen?.pill {
            let h = CGFloat(ToolbarAddressPanel.height(rows: commandBar.rowPlaces, barHeight: Double(pill.height))) + commandBar.extraHeight
            let w = CGFloat(ToolbarAddressPanel.width(pill: Double(pill.width), usual: Double(LittleMetrics.commandBarWidth),
                                                      room: Double(window.frame.maxX - LittleMetrics.rightMargin - pill.minX)))
            commandPanel.setFrame(NSRect(x: pill.minX, y: pill.maxY - h, width: w, height: h), display: true)
            return
        }
        let h = CommandBarView.height(forRows: commandBar.rowPlaces) + commandBar.extraHeight
        let w = commandBar.panelWidth
        let wf = window.frame
        if isCard {
            let inset = LittleMetrics.edgeInset
            let bar = LittleCard.barFrame(height: h, in: wf, inset: inset)
            let radius = max(0, (window as? LittleWindow)?.systemCornerRadius ?? LittleMetrics.cornerRadius) - inset
            let card = CommandBarCard(top: radius, bottom: bar.fills ? radius : LittleCard.barBottomRadius,
                                      closeTrailing: LittleCard.closeTrailing - inset, dividerInset: LittleCard.dividerInset - inset)
            if commandHost.card != card { commandHost.card = card }
            commandPanel.setFrame(bar.frame, display: true)
            return
        }
        commandPanel.setFrame(NSRect(x: wf.midX - w / 2, y: wf.maxY - wf.height / 3 - h, width: w, height: h), display: true)
    }

    func hideCommandPanel() {
        if commandPanel.parent != nil { window?.removeChildWindow(commandPanel) }
        let panel = commandPanel!
        let bar = commandBar
        // Not tied to self: the window may be closing (promotion), and the panel must still go.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
            if !bar.isOpen { panel.orderOut(nil); panel.level = .floating }
        }
        guard window?.isVisible == true else { return }
        // Once the bar has closed, the toolbar it held out may go (#435).
        DispatchQueue.main.async { [weak self] in self?.barHoldEnded() }
        if isCard {
            // The bar closes before its row runs: a row that opens a page expands the card by then.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isCard, !self.commandBar.isOpen else { return }
                self.dismissCard()
            }
            return
        }
        // Lost to another window, the keys stay there (#429).
        let lostTo = commandBarLostKeysTo
        commandBarLostKeysTo = nil
        let closing: CommandBarClosing = lostTo.map { .lostKeys(to: $0) } ?? .byBar
        guard closing.barsWindowTakesKeys else { return }
        window?.makeKeyAndOrderFront(nil)
        focusPage()
    }

    /// The window closes with the bar still open, which skips windowShouldClose when its page closed itself: by
    /// window.close(), or asked by a closing Peek (askPageBeforeClosing). A Peek's bar is drawn in the browser window, and
    /// stayed there over every tab (#2372). It goes now, not after hideCommandPanel's wait, so the keys are back in the
    /// card before the card gives them up. The browser window opening its own bar over a Peek takes it away too (#2435).
    func commandBarGoesWithWindow() {
        guard commandBar.isOpen else { return }
        commandBarLostKeysTo = .otherWindow
        commandBar.close()
        commandPanel.orderOut(nil)
    }

    /// Another app came to the front with the bar open: it stays with what was typed (#551, as in Arc),
    /// below the other app's windows rather than floating over them.
    private func commandBarWaitsForOpenBrowser() {
        if NSApp.isActive { commandPanel.makeKeyAndOrderFront(nil); return }
        commandPanel.waitsBehindOtherApps(over: window)
    }

    /// OpenBrowser stopped being the active app with the bar open: it waits under the app now in front, whatever became of its
    /// keys (MainWindowController.commandBarOpenBrowserLeft).
    func commandBarOpenBrowserLeft() {
        guard commandBar.isOpen, !isCard, let panel = commandPanel, panel.isVisible, panel.level != .normal else { return }
        panel.waitsBehindOtherApps(over: window)
    }

    /// OpenBrowser is in front again: the bar that waited takes the keys back. A click that brought OpenBrowser back
    /// closes it, as any click outside the bar does (MainWindowController.commandBarOpenBrowserCameBack).
    func commandBarOpenBrowserCameBack() {
        guard commandBar.isOpen, !isCard, window?.isVisible == true, let panel = commandPanel else { return }
        panel.level = .floating
        if let e = NSApp.currentEvent, [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(e.type), e.window !== panel {
            commandBarLostTheKeys()
            return
        }
        if !panel.isKeyWindow { panel.makeKeyAndOrderFront(nil) }
    }

    /// The bar's panel lost the keys, or a click went past it: a click in OpenBrowser closes the bar, another
    /// app coming to the front doesn't (CommandBarClosing).
    func commandBarLostTheKeys() {
        commandPanel.keysWent(owns: { [weak self] w in
            guard let self else { return false }
            return w === self.window?.drawnIn || w === self.popup || self.peekWindows.contains { $0 === w }
        }, finish: { [weak self] holder in
            guard let self, self.commandBar.isOpen, !self.commandPanel.isKeyWindow else { return }
            guard CommandBarClosing.closesBar(lostKeysTo: holder) else { self.commandBarWaitsForOpenBrowser(); return }
            self.commandBarLostKeysTo = holder
            self.commandBar.close()
        })
    }

    func handleCommit(_ s: Suggestion?, typed: String, mode: CommandBarMode) {
        let query = commandBar.query
        func open(_ url: String, address: Bool = false) { load(url, typed: typed, address: address, query: query) }
        guard let s else {
            if typed.isEmpty { return }
            let address = store.isAddress(typed, profile: state.profileID)
            open(address ? SuggestionEngine.urlFromInput(typed) : commandBar.engine.searchURL(typed), address: address)
            return
        }
        switch s.kind {
        case .switchToTab(let id):
            if !isIncognito { store.recordQuerySelection(query: query, url: s.url ?? "") }
            app.useNormalWindow()
            store.selectTab(id)
            app.main.showWindow(nil)
        case .archived(let id):
            app.useNormalWindow()
            store.restoreArchived(id)
            app.main.showWindow(nil)
        case .navigate:
            let address = TypedURL.navigation(typed: typed, rowURL: s.url, rowIsForTyped: typed == query,
                                              typedHosts: store.typedHosts(profile: state.profileID))
            open(address ?? commandBar.engine.searchURL(typed), address: address != nil)
        case .search:
            open(s.url ?? commandBar.engine.searchURL(typed))
        case .history, .topDomain:
            open(s.url ?? "", address: true)
        case .command(let id):
            app.perform(id)
        case .switchSpace(let id):
            // Switching spaces in a Little Window switches its own "Open in", not the browser
            // window's space (#316); the next Little Window follows the window used last again.
            // A Peek's follows the window it covers, and an incognito space switches the window
            // as before.
            if isPeek || store.isIncognito(space: id) {
                store.focusSpace(id)
            } else {
                target.pick(id)
            }
            refreshTarget()
            // The card is its bar: it stays open, now opening into the space picked.
            if isCard { openCommandBar() }
        case .moveToSpace(let id):
            promote(to: id)
        case .moveToFolder, .revealFolder:
            break
        }
    }

    /// Loads `url`, chosen for `typed`, in this window. `address`: it is an address entered, not a search; counted for the
    /// completion (#667). `query`: what the command bar's rows were for, nil for an address edited in place.
    private func load(_ url: String, typed: String, address: Bool, query: String? = nil) {
        var url = url, entered = address
        // Another app's address opens that app, with no page (#604).
        switch AppLinkPrompt.openTyped(url) {
        case .load: break
        case .openApp, .refuse: return
        case .search: url = commandBar.engine.searchURL(typed); entered = false
        }
        if !isIncognito {
            if let query { store.recordQuerySelection(query: query, url: url) }
            if entered { store.recordTyped(url: url, profile: state.profileID) }
        }
        navigate(url)
    }

    /// For `openbrowser://debug?littleShown`: the address pill's "Not secure" and host (#330).
    var debugReadout: String { strip?.debugReadout ?? "" }

    /// `openbrowser://debug?littleNav=<label>&click=back|forward|refresh`: a press and its release there.
    func debugClickNav(_ button: String) -> Bool {
        ["back", "forward", "refresh"].contains(button) && strip?.debugClick(button) == true
    }

    var debugNav: String {
        guard let bar = strip, let window, let frameView = window.contentView?.superview else { return "no bar" }
        // What a press at Back's centre reaches: the strip, or something over it (the traffic lights' group).
        func hitBack() -> String {
            let x = LittleNavButtons.left(of: .back) + LittleNavButtons.size / 2
            // The frame view has no superview: hitTest takes window coordinates.
            let v = frameView.hitTest(NSPoint(x: x, y: window.frame.height - 8 - LittleMetrics.controlHeight / 2))
            return v === bar ? "bar" : v.map { String(describing: type(of: $0)) } ?? "none"
        }
        return "\(bar.debugNav) hitBack=\(hitBack())"
    }

    /// `openbrowser://debug?littleAddress=<step>`: `click` on the address, `pill` on the pill's empty part, `release` (a
    /// click whose press NSPanel kept), `type:<text>` and `escape:<text>` for what is typed over the address before Return
    /// or Escape, `state` for nothing. Each logs, a moment later, what is edited, the command bar, the keys and the address.
    func debugAddress(_ step: String) {
        var verb = step
        switch step {
        case "click", "release": _ = strip?.debugClick("address", press: step == "click")
        case "pill": _ = strip?.debugClick("pill")
        default:
            for (prefix, name, commit) in [("type:", "return", true), ("escape:", "escape", false)] where step.hasPrefix(prefix) {
                strip?.debugAddressType(String(step.dropFirst(prefix.count)), commit: commit)
                verb = name
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, let strip = self.strip else { return OpenBrowserLog.note("little address \(verb): no strip") }
            let editing = strip.debugAddressText.map { "editing \($0), contrast \(Int(strip.debugAddressContrast))" } ?? "not editing"
            OpenBrowserLog.note("little address \(verb): \(editing), command bar \(self.debugCommandBarPlace), keys \(self.debugKeys), "
                + "shows \(strip.debugAddressShows)")
        }
    }

    private var debugCommandBarPlace: String {
        guard commandBar.isOpen, let panel = commandPanel, panel.isVisible else { return "closed" }
        guard let pill = strip?.addressBarOnScreen?.pill else { return "open" }
        let over = abs(panel.frame.minX - pill.minX) < 1 && abs(panel.frame.maxY - pill.maxY) < 1
        return over ? "over the address" : "open"
    }

    private var debugKeys: String {
        if commandPanel.isKeyWindow { return "bar" }
        guard let view = window?.firstResponder as? NSView else { return "other" }
        if strip?.isEditingAddress == true, view.isDescendant(of: shell.toolbarHost) { return "address" }
        return browser.map { view.isDescendant(of: $0.containerView) } == true ? "page" : "other"
    }

    /// `openbrowser://debug?littleBarSwipe=<label>&fingers=right|left[&points=n]`: a two-finger swipe of `n`
    /// points (default 120) made of the scroll events a trackpad sends, given to the address bar's
    /// own scrollWheel (#495). Logs what the bar made of them; the window acts as for a real swipe.
    func debugBarSwipe(_ label: String, fingersRight: Bool, points: CGFloat) {
        guard let bar = strip, let window else {
            OpenBrowserLog.note("little bar swipe \(label): no bar")
            return
        }
        let at = bar.convert(NSPoint(x: bar.bounds.midX, y: bar.bounds.midY), to: nil)
        func event(_ phase: CGScrollPhase, dx: CGFloat) -> NSEvent? {
            guard let cg = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 0, wheel2: Int32(dx), wheel3: 0) else { return nil }
            cg.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
            cg.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase.rawValue))
            cg.location = CGPoint(x: window.frame.minX + at.x, y: (NSScreen.screens.first?.frame.height ?? 0) - window.frame.minY - at.y)
            return NSEvent(cgEvent: cg)
        }
        // The fingers' direction: the deltas follow the device's scroll direction setting.
        let inverted = event(.began, dx: 0)?.isDirectionInvertedFromDevice ?? true
        let step: CGFloat = 10 * (fingersRight == inverted ? 1 : -1)
        let events = [event(.began, dx: 0)] + (0..<Int(points / 10)).map { _ in event(.changed, dx: step) } + [event(.ended, dx: 0)]
        var swiped: LittleBarSwipe.Direction?
        let before = actions.swipe
        actions.swipe = { direction in swiped = direction; before(direction) }
        for e in events.compactMap({ $0 }) { bar.scrollWheel(with: e) }
        actions.swipe = before
        OpenBrowserLog.note("little bar swipe \(label): \(swiped.map { "\($0)" } ?? "none") pages=\(NSEvent.isSwipeTrackingFromScrollEventsEnabled ? 1 : 0)")
    }

    /// `openbrowser://debug?littleCommit=<typed>`: the bar's "Switch to" row for `typed`, committed as ↩
    /// on it does; logs the rows found (#316).
    func debugCommit(_ typed: String) {
        let shown = isPeek ? nil : state.targetSpaceID
        let rows = commandBar.engine.suggestions(for: typed, mode: .newTab, currentTabID: nil, spaceShown: shown).items
        let row = rows.first { if case .switchSpace = $0.kind { true } else { false } }
        OpenBrowserLog.note("little commit \(typed): \(row?.title ?? "no Switch to row")")
        if let row { handleCommit(row, typed: typed, mode: .newTab) }
    }

    /// `openbrowser://debug?littleRow=<text in its address>&typed=<text>`: opens this window's ⌘L bar, types `typed`
    /// (nothing lists what the bar shows before typing), logs the row for that page as the bar lists it (its
    /// kind and the words at its end) and picks it, as ↩ on it does (#599).
    func debugPickRow(containing address: String, typed: String) {
        openCommandBar()
        commandBar.setQuery(typed)
        guard let row = commandBar.result.items.first(where: { $0.url?.contains(address) == true }) else {
            OpenBrowserLog.note("little row \(address): none in \(commandBar.result.items.count) rows")
            commandBar.close()
            return
        }
        let kind: String
        switch row.kind {
        case .switchToTab: kind = "tab"
        case .archived: kind = "archived"
        case .history: kind = "history"
        default: kind = "other"
        }
        OpenBrowserLog.note("little row \(address): kind=\(kind) trailing=\(row.trailing ?? "none")")
        commandBar.commit(row)
    }

    /// `openbrowser://debug?littleKey=<n>`: this window picked as Mission Control or App Exposé picks one: brought
    /// forward, made key, and its page takes the keyboard (#581).
    func debugPick() {
        window?.orderFront(nil)
        window?.makeKey()
        browser?.setFocused(true)
    }

    /// openbrowser://debug?littleMenu=<step>: drives the "Open in" menu (#331) and logs what it shows.
    /// open (as the ⌄ or ⇧⌘O), down<n> (↓ n times), type:<text> (the filter), close.
    /// A step after the open finds the menu as it was even when another app took the keyboard between
    /// steps (the scenario runs while the Mac is in use), which rightly closes the menu: then it opens again
    /// first, and every step it is driven by gives the same menu on a fresh one.
    func debugMenu(_ step: String) {
        if popup == nil, popupClosedByFocusLoss, step.hasPrefix("down") || step.hasPrefix("type:") {
            OpenBrowserLog.note("little menu \(step): closed by another app taking the keyboard, opened again")
            openPopup()
        }
        popupClosedByFocusLoss = false
        switch step {
        case "open": if popup == nil { openPopup() }
        case "close": closePopup()
        case let s where s.hasPrefix("down"): popup?.spaces?.debugMove(down: Int(s.dropFirst(4)) ?? 1)
        case let s where s.hasPrefix("type:"): popup?.spaces?.debugType(String(s.dropFirst(5)))
        default: break
        }
        var line = "chevron=\(state.showsChevron ? 1 : 0)"
        if let panel = popup, let window, let menu = panel.spaces {
            let f = panel.menuFrame, w = window.frame
            line += String(format: " menu=%.0fx%.0f top=%.0f right=%.0f ", f.width, f.height, w.maxY - f.maxY, w.maxX - f.maxX) + menu.debugState
        } else {
            line += " menu=closed"
        }
        OpenBrowserLog.note("little menu \(step): \(line)")
    }

    func navigate(_ url: String) {
        let empty = !hasPage && browser?.canGoBack == false
        expandCard()
        state.url = url
        openedURL = empty ? url : nil
        // An empty window's page is about:blank: loading over it left that entry behind the first
        // page, so Back and the swipe back went to a blank page instead of closing the window
        // (#495). A new page at the address starts its history there.
        if empty { replacePage(at: url) } else { browser?.loadURL(url) }
        focusPage()
    }
}
