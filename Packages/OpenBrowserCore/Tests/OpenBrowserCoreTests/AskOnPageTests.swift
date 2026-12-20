@testable import OpenBrowserCore
import Foundation
import Testing

struct AskOnPageTests {
    @Test func aFloatingToolbarLeavesTheAskCardInsideAShortFocusedPage() {
        let page = CGRect(x: 290, y: 10, width: 240, height: 180)
        let preferred = CGSize(width: 400, height: 499)
        let hidden = AskOnPageLayout.frame(preferred: preferred, page: page, inset: 10)
        let shown = AskOnPageLayout.frame(preferred: preferred, page: page, inset: 10, toolbarOverPage: 32)
        #expect(shown.maxY == hidden.maxY - 32)
        #expect(shown.height == hidden.height - 32)
        #expect(shown.minY == page.minY + 10)
        #expect(shown.width == 220 && shown.maxX == page.maxX - 10)
        let covered = AskOnPageLayout.frame(preferred: preferred, page: page, inset: 10, toolbarOverPage: 300)
        #expect(covered.height == 0 && covered.maxY == page.minY)
    }

    @Test func findFinalZeroBelongsToTheExactCurrentQueryGeneration() {
        var find = AskOnPage.FindState()
        let a = find.begin("absent")
        let acceptsPartial = find.accept(a.id, quote: false, identifier: 1, count: 0, activeMatch: 0, finalUpdate: false)
        #expect(acceptsPartial)
        #expect(!find.canAsk(query: "absent", enabled: true, forward: true))
        let b = find.begin("matching")
        let rejectsOldZero = !find.accept(a.id, quote: false, identifier: 1, count: 0, activeMatch: 0, finalUpdate: true)
        #expect(rejectsOldZero)
        #expect(find.count == nil && !find.canAsk(query: "matching", enabled: true, forward: true))
        let acceptsMatching = find.accept(b.id, quote: false, identifier: 2, count: 3, activeMatch: 1, finalUpdate: true)
        #expect(acceptsMatching)
        #expect(find.count == 3 && find.activeMatch == 1 && !find.canAsk(query: "matching", enabled: true, forward: true))
        let again = find.begin("absent")
        #expect(again.id != a.id)
        let rejectsFirstA = !find.accept(a.id, quote: false, identifier: 1, count: 0, activeMatch: 0, finalUpdate: true)
        #expect(rejectsFirstA)
        let acceptsNewZero = find.accept(again.id, quote: false, identifier: 3, count: 0, activeMatch: 0, finalUpdate: true)
        #expect(acceptsNewZero)
        #expect(find.canAsk(query: "absent", enabled: true, forward: true))
        #expect(!find.canAsk(query: "absent", enabled: false, forward: true))
        #expect(!find.canAsk(query: "absent", enabled: true, forward: false))
        #expect(!find.canAsk(query: "edited before native Find", enabled: true, forward: true))
        let continuesSession = find.begin("absent").id == again.id
        #expect(continuesSession, "next/previous keep the same query session")
        find.clear()
        let rejectsClosed = !find.accept(again.id, quote: false, identifier: 3, count: 0, activeMatch: 0, finalUpdate: true)
        #expect(rejectsClosed)
        let reopensFresh = find.begin("absent").id != again.id
        #expect(reopensFresh, "reopening identical text starts a fresh session")
    }

    @Test func onlyAnUnchangingUnfinishedFindStepNeedsRecovery() {
        var find = AskOnPage.FindState()
        let id = find.begin("cobalt").id
        find.accept(id, quote: false, identifier: 0, count: 3, activeMatch: 2, finalUpdate: true)
        var step = AskOnPage.FindStep(forward: false, from: find)
        func update(_ identifier: Int, _ count: Int, _ ordinal: Int, final: Bool = false) -> Bool {
            let before = find
            find.accept(id, quote: false, identifier: identifier, count: count, activeMatch: ordinal, finalUpdate: final)
            return step.needsRetry(find, after: before)
        }

        for i in 1...128 {
            #expect(!update(1, i, 1), "a growing count is progress")
            #expect(!update(1, i, 1), "a duplicate can arrive from another frame")
        }
        for i in 1...128 { #expect(!update(1, 128, i)) }
        for i in 2...128 { #expect(!update(i, 128, 1)) }
        for _ in 0..<128 {
            #expect(!update(129, 0, 0))
            #expect(!update(129, 3, 2, final: true))
        }
        for _ in 0..<64 {
            #expect(!update(130, 3, 3), "a new match is progress even if many frames repeat it")
        }
        for _ in 0..<64 {
            #expect(!update(131, 4, 2), "a changed total is not the stale result")
        }
        var retries = 0
        for _ in 0..<128 {
            if update(132, 3, 2) { retries += 1 }
        }
        #expect(retries == 1 && step.stalled)
        #expect(!update(132, 3, 3))
        #expect(!step.stalled, "progress cancels a queued retry")
        for _ in 0..<128 { #expect(!update(132, 3, 2, final: true)) }
        for _ in 0..<128 { #expect(!update(-1, 3, 2)) }
    }

    @Test func quoteUnknownAndEmptyFindResultsNeverAuthorizeAsk() {
        for query in ["", "\r", " "] {
            var find = AskOnPage.FindState()
            let request = find.begin(query)
            _ = find.accept(request.id, quote: false, identifier: 0, count: 0, activeMatch: 0, finalUpdate: true)
            #expect(!find.canAsk(query: query, enabled: true, forward: true))
        }
        var find = AskOnPage.FindState()
        let request = find.begin("a question")
        let rejectsWrongPurpose = !find.accept(request.id, quote: true, identifier: 1, count: 0, activeMatch: 0, finalUpdate: true)
        #expect(rejectsWrongPurpose)
        _ = find.accept(request.id, quote: false, identifier: 1, count: 0, activeMatch: 0, finalUpdate: false)
        _ = find.accept(request.id, quote: false, identifier: 1, count: -1, activeMatch: -1, finalUpdate: true)
        #expect(!find.canAsk(query: "a question", enabled: true, forward: true), "a negative final must not promote a partial zero")
        let quote = find.begin("a question", purpose: .quote)
        #expect(quote.id != request.id)
        _ = find.accept(quote.id, quote: true, identifier: 2, count: 0, activeMatch: 0, finalUpdate: true)
        #expect(!find.canAsk(query: "a question", enabled: true, forward: true))
        let restoresOrdinary = find.begin("a question").id != quote.id
        #expect(restoresOrdinary, "restoring ordinary Find uses a new session")
    }

    @Test(Upstream.issue(393)) func quotesRequireTheExactTransmittedSource() throws {
        let draft = AskOnPage.Draft(excerpts: ["The answer is solar power."], answer: "Mostly solar power.", keyAnswer: "solar power")
        let valid = try #require(AskOnPage.completeAnswer(draft, source: "The answer is solar\n\t power."))
        #expect(valid.quotes.first?.state == .verified && valid.hasVerifiedQuote)
        #expect(valid.emphasisRange == NSRange(location: 7, length: 11))
        #expect(AskOnPage.completeAnswer(draft, source: "The answer is Solar power.")?.quotes.first?.state == .notFound)
        #expect(AskOnPage.completeAnswer(draft, source: "The answer is solar power!")?.quotes.first?.state == .notFound)
        #expect(AskOnPage.completeAnswer(draft, source: "This is only the transmitted page introduction.")?.hasVerifiedQuote == false)
    }

    /// The model types a hyphen and straight quotes where the page prints an en dash and curly quotes
    /// (Wikipedia's "designed in 1956–1957"): the same punctuation, so the quote is on the page, and Find
    /// looks for the page's own characters. A different mark ("!" for ".") still isn't.
    @Test(Upstream.issue(393)) func typographicVariantsOfTheSamePunctuationMatch() throws {
        let source = "Helvetica is a typeface designed in 1956–1957 by Max Miedinger. It was called “Neue Haas Grotesk” at first."
        let draft = AskOnPage.Draft(excerpts: ["designed in 1956-1957 by Max Miedinger.", "It was called \"Neue Haas Grotesk\" at first."],
                                    answer: "Max Miedinger.", keyAnswer: "Max Miedinger")
        let answer = try #require(AskOnPage.completeAnswer(draft, source: source))
        #expect(answer.quotes.map(\.state) == [.verified, .verified])
        #expect(answer.quotes.map(\.findText) == ["designed in 1956–1957 by Max Miedinger.", "It was called “Neue Haas Grotesk” at first."])
        #expect(answer.quotes.map(\.text) == draft.excerpts, "the card shows the answer's quote as written")
        let other = AskOnPage.Draft(excerpts: ["designed in 1956-1957 by Max Miedinger!"], answer: "Max Miedinger.", keyAnswer: nil)
        #expect(AskOnPage.completeAnswer(other, source: source)?.quotes.first?.state == .notFound)
        let exact = try #require(AskOnPage.completeAnswer(.init(excerpts: ["It was called"], answer: "Yes.", keyAnswer: nil), source: source))
        #expect(exact.quotes.first?.findText == "It was called")
    }

    @Test func literalSourceCharactersAreDataRatherThanMarkup() throws {
        let source = "Budget < €40 & the editor says \"use <excerpt> literally\". Café stays unchanged."
        let quote = "Budget < €40 & the editor says \"use <excerpt> literally\"."
        let answer = try #require(AskOnPage.completeAnswer(.init(excerpts: [quote, "Cafe\u{301} stays unchanged."],
            answer: "Budget is below €40.", keyAnswer: "€40"), source: source))
        #expect(answer.quotes.map(\.text) == [quote, "Cafe\u{301} stays unchanged."])
        #expect(answer.quotes.allSatisfy { $0.state == .verified })
        #expect(!answer.historyText.contains("&lt;"), "native rendering/history retain actual visible source text")
        let encoded = quote.replacingOccurrences(of: "<", with: "&lt;")
        #expect(AskOnPage.completeAnswer(.init(excerpts: [encoded], answer: "Budget is below €40.", keyAnswer: "€40"), source: source)?.hasVerifiedQuote == false)
    }

    @Test(Upstream.issue(393)) func partialFieldsNeverEnableEvidence() {
        let partial = AskOnPage.partialAnswer(.init(excerpts: ["A fact."], answer: "A fact", keyAnswer: "fact"))
        #expect(!partial.isComplete && !partial.hasVerifiedQuote && partial.quotes.first?.state == .unverified)
        #expect(AskOnPage.partialAnswer(.init()).text.isEmpty)
    }

    @Test func joinedEmojiAndPersianFormatScalarsSurviveNativeAnswers() throws {
        let text = "👩‍💻 می‌روم"
        let answer = try #require(AskOnPage.completeAnswer(.init(excerpts: [text], answer: text, keyAnswer: "می‌روم"), source: text))
        #expect(answer.text == text && answer.quotes.first?.text == text && answer.hasVerifiedQuote)
        #expect(answer.emphasisRange == NSRange(location: 6, length: 6))
        #expect(AskOnPage.partialAnswer(.init(excerpts: [text], answer: text, keyAnswer: "می‌روم")).text == text)
    }

    @Test func zeroOrInvalidCitationsDoNotInvalidateAnOtherwiseCompleteAnswer() throws {
        let guess = try #require(AskOnPage.completeAnswer(.init(excerpts: [], answer: "I guess Brooklyn, but it is not on the page.", keyAnswer: "Brooklyn"), source: "A fact."))
        #expect(guess.isComplete && guess.quotes.isEmpty && !guess.hasVerifiedQuote)
        let mixed = try #require(AskOnPage.completeAnswer(.init(excerpts: ["A fact.", "An invention."], answer: "A mixed answer.", keyAnswer: "mixed"), source: "A fact."))
        #expect(mixed.quotes.map(\.state) == [.verified, .notFound])
    }

    @Test(Upstream.issue(417), arguments: [
        // The reporter's questions on a release page (13 Nov 2026), and other ways to ask for one.
        "summarize the top featuress", "list out all the features released today", "Summarize this page.",
        "summarise it in bullet points", "what are the key points?", "tl;dr", "TLDR please", "give me an overview of the history",
        "List the main exports", "make a list of the fixes", "Sum up the article", "What are the main takeaways?",
    ])
    func aSummaryOrAListIsAnsweredWithoutQuotes(question: String) {
        #expect(AskOnPage.Form(question: question) == .summary)
    }

    @Test(Upstream.issue(417), arguments: [
        // Questions keep Arc's quote and short answer; so does a summary that asks for quotes.
        "what is Instant Links?", "When did Haiti become independent?", "Is the moon on the list?", "Who listed it?",
        "summarize with quotes from the page", "List the fixes with references", "give me a summary and cite the page",
        "Where does it say the summary is due?", "What is a bulletin?",
    ])
    func aQuestionOrAnAskedForQuoteIsAnsweredWithQuotes(question: String) {
        #expect(AskOnPage.Form(question: question) == .quoted)
    }

    @Test(Upstream.issue(417)) func aSummarysPointsEachGetALineOnce() {
        // The model's points for "give me a short summary of the fixes" on a page with three fixes.
        let points = ["A ⌃, ⌥ or F-key App Shortcut works while a page has the keyboard.", "• A space’s emoji draws itself.",
                      " ", "Docked pages keep square corners.", "A ⌃, ⌥ or F-key App Shortcut works while a page has the keyboard.",
                      "a space’s  emoji draws itself."]
        let listed = AskOnPage.listed(points: points)
        #expect(listed == "• A ⌃, ⌥ or F-key App Shortcut works while a page has the keyboard.\n• A space’s emoji draws itself.\n• Docked pages keep square corners.")
        #expect(AskOnPage.lines(listed).count == 3)
        #expect(AskOnPage.listed(points: []).isEmpty)
    }

    @Test func completeRequiredFieldsAreStillRequired() {
        for draft in [AskOnPage.Draft(answer: "Answer", keyAnswer: "Answer"), .init(excerpts: [], keyAnswer: "Answer"),
                      .init(excerpts: [], answer: " ", keyAnswer: " ")] {
            #expect(AskOnPage.completeAnswer(draft, source: "A fact.") == nil)
        }
    }

    @Test(arguments: [nil, "", "09:30 Elm Street", "a 09:30"] as [String?])
    func unusableEmphasisKeepsTheExactNativeAnswer(hint: String?) throws {
        let text = "L'observatoire ouvre à 09:30 sur Elm Street."
        let answer = try #require(AskOnPage.completeAnswer(.init(excerpts: ["A fact."], answer: text, keyAnswer: hint), source: "A fact."))
        #expect(answer.text == text && answer.historyText.contains(text))
        #expect(answer.emphasisRange == nil && answer.quotes.first?.state == .verified)
    }

    @Test func transformationsCanBeMultilineAndEmphasizeTheWholeAnswer() throws {
        let text = "Première ligne: une traduction complète.\nDeuxième ligne: encore une phrase, au-delà de dix mots."
        let result = try #require(AskOnPage.completeAnswer(.init(excerpts: [], answer: text, keyAnswer: text), source: "Original page"))
        #expect(result.text == text && result.emphasisRange == NSRange(location: 0, length: text.utf16.count))
    }

    @Test func nativeFieldBoundsPreserveGraphemesAndRejectOversizedFinals() {
        let draft = AskOnPage.Draft(excerpts: ["A fact."], answer: String(repeating: "📄", count: 20_000), keyAnswer: "📄")
        let partial = AskOnPage.partialAnswer(draft)
        #expect(partial.text.utf8.count <= 65_536 && partial.text.allSatisfy { $0 == "📄" })
        #expect(AskOnPage.completeAnswer(draft, source: "A fact.") == nil)
        #expect(AskOnPage.completeAnswer(.init(excerpts: Array(repeating: "A fact.", count: 5), answer: "Fact", keyAnswer: "Fact"), source: "A fact.") == nil)
    }

    @Test(Upstream.issue(393)) func historyEvictsWholePairsAndRemembersTheOmission() {
        var history = AskOnPage.History()
        for n in 0...12 { history.append(.init(question: "Question \(n)", answer: "Answer \(n)")) }
        #expect(history.turns.count == 12)
        #expect(history.turns.first == .init(question: "Question 1", answer: "Answer 1"))
        #expect(history.turns.last == .init(question: "Question 12", answer: "Answer 12"))
        #expect(history.olderMessagesHidden)
        history.append(.init(question: "New question", answer: String(repeating: "📄", count: 17_000)))
        #expect(history.turns.isEmpty, "an oversized pair is omitted, never split")
        history.append(.init(question: "Small question", answer: "Small answer"))
        #expect(history.turns == [.init(question: "Small question", answer: "Small answer")])
        #expect(history.olderMessagesHidden)
    }
}

struct AskOnPageNativePresentationTests {
    @Test(Upstream.issue(393))
    func fixtureQuotesTheActualFittedSentenceWithoutRepair() throws {
        let source = "Welcome to the page. Reactions fill the camera frame with effects! Other things here."
        let draft = AskOnPage.fixtureDraft(question: "How do reactions work?", source: source)
        let answer = try #require(AskOnPage.completeAnswer(draft, source: source))
        #expect(answer.quotes.map(\.text) == ["Reactions fill the camera frame with effects!"])
        #expect(answer.quotes.first?.state == .verified)
        #expect(!answer.text.contains("<excerpt>"))
    }

    @Test(Upstream.issue(393))
    func pageFractionDisclosureKeepsItsVisibleWording() {
        #expect(AskOnPagePrompt.fractionLine(0.81) == "This page was long, so I read the first 81%.")
        #expect(AskOnPagePrompt.fractionLine(nil) == nil)
        #expect(AskOnPagePrompt.fractionLine(1) == nil)
        #expect(AskOnPagePrompt.fractionLine(0.999) == "This page was long, so I read the first 99%.")
        #expect(AskOnPagePrompt.fractionLine(0.001) == "This page was long, so I read the first 1%.")
    }
}

struct AskOnPagePolicyTests {
    @Test func eligibilityMatchesLegacyWebAndPrivateTypeRules() {
        for scheme in ["http", "https", "HTTP", "HTTPS"] {
            #expect(AskOnPagePolicy.canAsk(page: URL(string: "\(scheme)://example.test/article"), incognito: false, documentKind: .html))
        }
        for url in [nil, "file:///tmp/article.html", "openbrowser://settings", "chrome://version", "about:blank", "https://search.arc.net/path", "https://SEARCH.ARC.NET/path", "https://SeArCh.ArC.NeT/path"] as [String?] {
            #expect(!AskOnPagePolicy.canAsk(page: url.flatMap(URL.init(string:)), incognito: false, documentKind: .unknown))
        }
        for kind in [AskOnPagePolicy.DocumentKind.pdf, .image, .movie] {
            #expect(!AskOnPagePolicy.canAsk(page: URL(string: "https://example.test/extensionless"), incognito: false, documentKind: kind))
        }
        for kind in [AskOnPagePolicy.DocumentKind.unknown, .html, .other] {
            #expect(AskOnPagePolicy.canAsk(page: URL(string: "https://example.test/article"), incognito: false, documentKind: kind))
            #expect(!AskOnPagePolicy.canAsk(page: URL(string: "https://example.test/article"), incognito: true, documentKind: kind))
        }
        #expect(AskOnPagePolicy.canAsk(page: URL(string: "https://sub.search.arc.net/article"), incognito: false, documentKind: .html))
    }
    @Test(Upstream.issue(393)) func placeholdersAreArcs() {
        // A page that can't be asked keeps the find bar's own words, Arc's ASCII dots (#1812), not a second spelling.
        #expect(AskOnPagePolicy.placeholder(canAsk: false, inConversation: false) == FindBarLayout.placeholder)
        #expect(AskOnPagePolicy.placeholder(canAsk: false, inConversation: false) == "Find in page...")
        #expect(AskOnPagePolicy.placeholder(canAsk: true, inConversation: false) == "Find or ask…")
        #expect(AskOnPagePolicy.placeholder(canAsk: true, inConversation: true) == "Ask a question…")
    }

    /// A Peek's ⌘F is the card too, under the same setting and model as a browser window's (#1097).
    @Test(Upstream.issue(1097)) func aPeekAsksAsABrowserWindowDoes() {
        for window in [AskOnPagePolicy.Window.browser, .peek] {
            #expect(AskOnPagePolicy.offered(in: window, setting: true, modelAvailable: true))
            #expect(!AskOnPagePolicy.offered(in: window, setting: false, modelAvailable: true))
            #expect(!AskOnPagePolicy.offered(in: window, setting: true, modelAvailable: false))
            #expect(!AskOnPagePolicy.offered(in: window, setting: false, modelAvailable: false))
        }
    }

    @Test func aLittleWindowKeepsThePlainFindBar() {
        #expect(!AskOnPagePolicy.offered(in: .littleWindow, setting: true, modelAvailable: true))
    }

    @Test func askOnPageIsOffByDefaultAndRoundTrips() throws {
        #expect(AppSettings().askOnPage == false)
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).askOnPage == false)
        var on = AppSettings()
        on.askOnPage = true
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(on)).askOnPage)
    }
    @Test(Upstream.issue(393))
    func returnRequiresAnOwnedFinalZeroAndNeverAsksBackward() {
        let r = AskOnPagePolicy.returnKey
        #expect(r("", true, false, true, true) == nil)
        #expect(r("   ", true, true, true, true) == nil)
        #expect(r("solar", false, false, true, true) == .nextMatch)
        #expect(r("how do reactions work", false, false, true, true) == .nextMatch)
        #expect(r("how do reactions work", true, false, true, true) == .ask)
        #expect(r("how do reactions work", true, false, true, false) == .nextMatch)
        #expect(r("solar", false, true, true, true) == .ask)
        #expect(r("solar", true, true, true, false) == .nextMatch)
        #expect(r("question", true, false, false, true) == .nextMatch)
    }
}

/// ⌘F with Ask on Page offered is the find bar, grown into Ask only when Return would ask (UI audit C1).
struct AskOnPageBarTests {
    /// Before, the setting and a ready model swapped in a 400 × 48 card with 16 pt text; now the bar is the find bar's 300
    /// until the words aren't on the page.
    @Test func itFindsAtTheFindBarsWidthUntilReturnWouldAsk() {
        let asks = AskOnPageBar.asks
        #expect(AskOnPageBar.findWidth == FindBarLayout.size.width && AskOnPageBar.findWidth == 300)
        #expect(AskOnPageBar.askWidth == AskOnPageLayout.maximumWidth && AskOnPageBar.askWidth == 400)
        // Empty, a word on the page, a search the page hasn't finished answering: the find bar.
        #expect(!asks("", false, false, true))
        #expect(!asks("   ", true, false, true))
        #expect(!asks("StandBy", false, false, true))
        #expect(!asks("how do reactions work?", false, false, true))
        #expect(AskOnPageBar.width(asks: false, inConversation: false) == 300)
        // The page's final answer is none: Return asks, so the bar grows and says so.
        #expect(asks("how do reactions work?", true, false, true))
        #expect(asks("summarize", true, false, true))
        #expect(asks("tl;dr", true, false, true))
        #expect(AskOnPageBar.width(asks: true, inConversation: false) == 400)
        // A page that can't be asked (a PDF, a private window) stays the find bar, NOT FOUND and all.
        #expect(!asks("how do reactions work?", true, false, false))
        // In a conversation Return asks whatever the page has, and the bar stays grown with the field empty.
        #expect(asks("StandBy", false, true, true))
        #expect(!asks("", false, true, true))
        #expect(AskOnPageBar.width(asks: false, inConversation: true) == 400)
    }

    /// Return asks exactly when AskOnPagePolicy.returnKey says it does: the pill never offers what Return won't do.
    @Test func thePillShowsExactlyWhenReturnAsks() {
        for query in ["", " ", "StandBy", "how do reactions work?"] {
            for finalZero in [false, true] {
                for inConversation in [false, true] {
                    for canAsk in [false, true] {
                        let ret = AskOnPagePolicy.returnKey(query: query, finalZero: finalZero, inConversation: inConversation,
                                                            canAsk: canAsk, forward: true)
                        #expect(AskOnPageBar.asks(query: query, finalZero: finalZero, inConversation: inConversation, canAsk: canAsk)
                                == (ret == .ask))
                    }
                }
            }
        }
    }

    /// The pill takes NOT FOUND's place: what Return will do, in the slot that says what it would have found.
    @Test func thePillStandsWhereNotFoundWould() {
        #expect(AskOnPageBar.trailing(query: "how do reactions work?", matches: 0, active: 0, asks: true)
                == .init(find: .nothing, pill: true))
        #expect(AskOnPageBar.trailing(query: "how do reactions work?", matches: 0, active: 0, asks: false)
                == .init(find: .notFound, pill: false))
        // In a conversation the words may be on the page: their count and arrows stay, the pill joins them.
        #expect(AskOnPageBar.trailing(query: "StandBy", matches: 3, active: 2, asks: true) == .init(find: .matches("2/3"), pill: true))
        #expect(AskOnPageBar.trailing(query: "StandBy", matches: 3, active: 2, asks: false) == .init(find: .matches("2/3"), pill: false))
        #expect(AskOnPageBar.trailing(query: "", matches: nil, active: 0, asks: false) == .init(find: .nothing, pill: false))
        #expect(AskOnPageBar.pillTitle == "Ask ↩")
    }

    /// Esc folds the bar back one step at a time: the answer, then the question, then the bar, as the prototype Ivan tried.
    @Test func escapeCollapsesBackToFindBeforeItCloses() {
        #expect(AskOnPageBar.escape(asks: true, inConversation: true) == .endConversation)
        #expect(AskOnPageBar.escape(asks: false, inConversation: true) == .endConversation)
        #expect(AskOnPageBar.escape(asks: true, inConversation: false) == .clear)
        // The find bar: Esc closes it, as Arc's.
        #expect(AskOnPageBar.escape(asks: false, inConversation: false) == .close)
    }

    /// Each letter of a question starts a new search; until the page answers it the bar stays as it was, instead of
    /// shrinking to the find bar between two letters and growing again.
    @Test func typingAQuestionKeepsTheBarGrownWhileThePageSearches() {
        let shows = AskOnPageBar.shows
        // "How do reactions w" was answered none; "How do reactions wo" is being searched.
        #expect(shows("How do reactions wo", false, true, true, false, true))
        // The page answers none again: still grown.
        #expect(shows("How do reactions wo", true, false, true, false, true))
        // A word the page has, still being searched, after a question: grown until the page says it has it.
        #expect(shows("StandBy", false, true, true, false, true))
        #expect(!shows("StandBy", false, false, true, false, true))
        // A search being answered never grows a bar that was finding.
        #expect(!shows("How do", false, true, false, false, true))
        // An empty field or a page that can't be asked is the find bar whatever it showed.
        #expect(!shows("", false, true, true, false, true))
        #expect(!shows("How do", false, true, true, false, false))
        // Settled, it is exactly `asks`.
        for finalZero in [false, true] {
            for inConversation in [false, true] {
                #expect(shows("How do", finalZero, false, true, inConversation, true)
                        == AskOnPageBar.asks(query: "How do", finalZero: finalZero, inConversation: inConversation, canAsk: true))
            }
        }
    }

    /// It grows over a fifth of a second, easing out, its trailing edge and top still.
    @Test func itGrowsOverAFifthOfASecondFromItsTrailingEdge() {
        #expect(AskOnPageBar.growDuration == 0.2)
        let find = CGRect(x: 600, y: 500, width: 300, height: 32), ask = CGRect(x: 500, y: 500, width: 400, height: 32)
        #expect(AskOnPageBar.frame(from: find, to: ask, at: 0) == find)
        #expect(AskOnPageBar.frame(from: find, to: ask, at: 0.2) == ask)
        #expect(AskOnPageBar.frame(from: find, to: ask, at: 1) == ask)
        var last = find.width
        for step in 1...11 {
            let f = AskOnPageBar.frame(from: find, to: ask, at: Double(step) / 60)
            #expect(f.maxX == find.maxX && f.maxY == find.maxY && f.height == 32)
            #expect(f.width >= last && f.width == f.width.rounded())
            last = f.width
        }
        // Easing out: past half the travel in the first quarter of the time.
        #expect(AskOnPageBar.frame(from: find, to: ask, at: 0.05).width > 350)
        // Shrinking back is the same curve the other way.
        #expect(AskOnPageBar.frame(from: ask, to: find, at: 0.2) == find)
        #expect(AskOnPageBar.frame(from: ask, to: find, at: 0.05).width < 350)
    }
}

struct AskOnPageToneTests {
    @Test func theSpacesHueAtAReadableStrength() {
        // Arc's lavender space (#B9A3D9-ish) gives a mid purple: blue and red over green.
        let purple = AskOnPageTone(themeHex: "#B9A3D9").questionOnLight
        #expect(purple.b > purple.r && purple.r > purple.g)
        #expect(max(purple.r, purple.g, purple.b) > 0.5 && max(purple.r, purple.g, purple.b) < 0.75)
        let grey = AskOnPageTone(themeHex: "#DDDDDD").questionOnLight
        #expect(abs(grey.r - 0.22) < 0.005 && abs(grey.g - 0.24) < 0.005 && abs(grey.b - 1) < 0.005)
        // On the dark card the same purple is light and keeps its hue.
        let onDark = AskOnPageTone(themeHex: "#B9A3D9").questionOnDark
        #expect(onDark.b > onDark.r && onDark.r > onDark.g)
    }

    /// Every preset's colours and the hue wheel at several strengths, on both cards: the question
    /// reads at WCAG AA, and so does the Ask button's white text. Before #408 the dark card showed
    /// the light card's purple at 2–3:1, and a saturated blue space read 1.5:1 even on its own card.
    @Test(Upstream.issue(408)) func everyQuestionReadsOnItsCard() {
        var swatches = SpaceTheme.presets.flatMap { [$0.accent].compactMap { $0 } + $0.colors }
        swatches += ["#DDDDDD", "#000000", "#FFFFFF", "#C7CAFF", "#0000FF", "#FFFF00", "#00FF00", "#FF0000"]
        for hue in stride(from: 0, to: 360, by: 15) {
            for (s, v) in [(0.2, 0.9), (0.6, 0.6), (1.0, 1.0), (1.0, 0.3)] {
                let c = AskOnPageTone.rgb(h: Double(hue) / 360, s: s, v: v)
                swatches.append(String(format: "#%02X%02X%02X", Int(c.r * 255), Int(c.g * 255), Int(c.b * 255)))
            }
        }
        let white: AskOnPageTone.RGB = (1, 1, 1)
        for hex in swatches {
            let tone = AskOnPageTone(themeHex: hex)
            for dark in [false, true] {
                let card = AskOnPageTone.card(dark: dark)
                let ratio = AskOnPageTone.contrast(tone.question(dark: dark), (card, card, card))
                #expect(ratio >= 4.5, "\(hex) on the \(dark ? "dark" : "light") card: \(ratio)")
            }
            #expect(AskOnPageTone.contrast(tone.button, white) >= 4.5, "Ask on \(hex)")
        }
    }

    static func hsl(_ c: AskOnPageTone.RGB) -> (h: Double, s: Double, l: Double) {
        let x = SpaceTheme.hsl(RGB(c.r, c.g, c.b)); return (x.h, x.s, x.l)
    }

    /// #490: the card kept only the space's hue and raised its saturation (to 0.55 on the light card),
    /// so a sage space asked in a loud green. It now moves only the space colour's lightness: Arc's muted
    /// sage and slate swatches keep their saturation on both cards, a vivid green is never bolder than
    /// itself, and every one still reads at 4.5:1.
    @Test(Upstream.issue(490), arguments: ["#7AA982", "#666789", "#226149", "#34E895"])
    func theCardKeepsTheSpacesSaturation(hex: String) {
        let tone = AskOnPageTone(themeHex: hex)
        let own = HexColor.components(hex)!
        let source = Self.hsl((own.r, own.g, own.b))
        for (dark, q) in [(false, tone.questionOnLight), (true, tone.questionOnDark)] {
            let got = Self.hsl(q)
            #expect(abs(got.s - source.s) < 0.03 || got.l < 0.02 || got.l > 0.98, "\(hex) \(dark ? "dark" : "light"): s \(got.s) vs \(source.s)")
            #expect(abs(got.h - source.h) < 0.01, "\(hex) hue")
            let card = AskOnPageTone.card(dark: dark)
            #expect(AskOnPageTone.contrast(q, (card, card, card)) >= 4.5)
        }
        // Sage and slate stay muted (the old recipe pushed both past 0.55).
        if hex == "#7AA982" || hex == "#666789" { #expect(Self.hsl(tone.button).s < 0.3) }
    }

    /// The colourless default asks in Arc's default blue at mid strength, not its near-black navy half.
    @Test(Upstream.issue(490), arguments: ["#010220", "#C8CAFF"])
    func theColourlessDefaultAsksInArcsBlue(hex: String) {
        let b = AskOnPageTone(themeHex: hex).button
        #expect(b.b > b.r && b.b > b.g && AskOnPageTone.luminance(b) > 0.05)
    }

    /// The reporter's case: a light space (Arc's lavender preset) with macOS dark. The dark card's
    /// question is a light lavender, not the light card's purple.
    @Test(Upstream.issue(408)) func lightSpaceOnDarkMacGetsALightQuestion() {
        let tone = AskOnPageTone(themeHex: "#C8CAFF")
        let q = tone.questionOnDark
        #expect(AskOnPageTone.luminance(q) > 0.25)
        #expect(q.b > q.g)
        #expect(AskOnPageTone.luminance(tone.questionOnLight) < 0.2)
    }
    @Test(Upstream.issue(393))
    func askLayoutCapsConversationAndFitsTheFocusedPage() {
        for page in [CGRect(x: 100, y: 200, width: 900, height: 700), CGRect(x: -600, y: 40, width: 240, height: 160),
                     CGRect(x: 1, y: 2, width: 8, height: 6), .zero] {
            let panel = AskOnPageLayout.frame(preferred: CGSize(width: 400, height: 498), page: page, inset: 10)
            #expect(panel.width >= 0 && panel.width <= 400 && panel.height >= 0)
            #expect(panel.minX >= page.minX && panel.maxX <= page.maxX && panel.minY >= page.minY && panel.maxY <= page.maxY)
        }
        let wide = AskOnPageLayout.frame(preferred: CGSize(width: 400, height: 498),
                                        page: CGRect(x: 0, y: 0, width: 900, height: 700), inset: 10)
        #expect(wide.size == CGSize(width: 400, height: 498))
        #expect(AskOnPageLayout.conversationHeight(content: 900, input: 48, available: 700) == 450)
        #expect(AskOnPageLayout.conversationHeight(content: 100, input: 48, available: 700) == 100)
        #expect(AskOnPageLayout.conversationHeight(content: 900, input: 48, available: 140) == 92)
        #expect(AskOnPageLayout.conversationHeight(content: 900, input: 100, available: 80) == 0)
    }

    @Test(Upstream.issue(417)) func aStreamedAnswerReachesTheCardTenTimesASecond() {
        var pacing = AskOnPageStreamPacing()
        #expect(pacing.delay(at: 5.0) == 0)
        pacing.shown(at: 5.0)
        #expect(abs(pacing.delay(at: 5.02) - 0.08) < 1e-9)
        #expect(pacing.delay(at: 5.1) == 0)
        #expect(pacing.delay(at: 7) == 0)
        // Fifty snapshots a second for two seconds: about twenty reach the card.
        var p = AskOnPageStreamPacing(), shown = 0, due: TimeInterval?
        for i in 0..<100 {
            let now = Double(i) * 0.02
            if let d = due, now >= d { p.shown(at: d); shown += 1; due = nil }
            if due == nil {
                let wait = p.delay(at: now)
                if wait == 0 { p.shown(at: now); shown += 1 } else { due = now + wait }
            }
        }
        #expect((19...21).contains(shown))
    }

    @Test(Upstream.issue(417)) func aStreamingAnswerIsDrawnLineByLine() {
        #expect(AskOnPage.lines("Key points:\n\n• one\n• two") == ["Key points:", " ", "• one", "• two"])
        #expect(AskOnPage.lines("one line") == ["one line"])
    }
}
