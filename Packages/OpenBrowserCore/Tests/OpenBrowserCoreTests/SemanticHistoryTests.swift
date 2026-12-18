import Foundation
import OpenBrowserCore
import Testing

struct SemanticHistoryTests {
    @Test func localConsentAndExclusions() throws {
        var settings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(!settings.semanticHistory)
        settings.semanticHistory = true
        settings.semanticHistoryExcludedSites = ["example.org"]
        let saved = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(saved.semanticHistory && saved.semanticHistoryExcludedSites == ["example.org"])
        #expect(!saved.forSync().semanticHistory && saved.forSync().semanticHistoryExcludedSites.isEmpty)
        #expect(!AppSettings().applyingSynced(saved).semanticHistory)
        #expect(saved.applyingSynced(AppSettings()).semanticHistory)
        #expect(SemanticHistory.site(" https://EXAMPLE.org/path?q=1 ") == "example.org")
        #expect(SemanticHistory.site("not a domain") == nil)
        #expect(SemanticHistory.site("...") == nil)
        #expect(SemanticHistory.site("*.example.org") == nil)
        for address in ["file:///a", "chrome://history", "https://example.org/", "https://private.example.org./notes",
                        "https://user:secret@other.example/"] {
            #expect(!SemanticHistory.allows(address, excluding: saved.semanticHistoryExcludedSites))
        }
        #expect(SemanticHistory.allows("https://anotherexample.org", excluding: saved.semanticHistoryExcludedSites))
    }

    @Test func queryAndPassages() {
        for q in ["", "git", "github.com", "a b", "https://example.org/ and more", "/path/to my files"] {
            #expect(SemanticHistory.query(q) == nil)
        }
        #expect(SemanticHistory.query("   Free up RAM ") == "free up ram")
        let url = "https://example.org/save-battery?secret=1#fragment"
        let basic = SemanticHistory.passages(url: url, title: "A title")
        #expect(basic == ["A title example.org save battery"])
        let passages = SemanticHistory.passages(url: url, title: "A title", description: "A useful description",
                                                text: "## Power settings\n" + String(repeating: "A very long passage of meaningful text. ", count: 70))
        #expect(passages.count == 4)
        #expect(passages.first?.contains("A useful description") == true)
        #expect(passages[1] == "A very long passage of meaningful text.")
        #expect(passages[2].hasPrefix("Power settings A very long passage"))
        #expect(!passages.joined().contains("secret") && !passages.joined().contains("fragment"))
        #expect(SemanticHistory.weight(0) == 1 && SemanticHistory.weight(1) == 0.95 && SemanticHistory.weight(3) == 0.9)
    }

    @Test func pastedIntroIsNotDilutedByThePageAroundIt() {
        let sentence = "The existing sidebar address now shows domain / page title"
        #expect(SemanticHistory.query(sentence) == sentence.lowercased())
        let passages = SemanticHistory.passages(url: "https://example.org/pull/4", title: "A pull request",
            text: "## What and why\n\(sentence). Each split pane shows the title of its own page.\n" +
                String(repeating: "Additional details about the change. ", count: 40))
        #expect(passages.count == 4)
        #expect(passages[1] == sentence + ".")
        #expect(passages[2].contains("Each split pane"))
    }

    @Test func relevanceAndBehavior() {
        #expect(SemanticHistory.relevance(.nan) == 0)
        #expect(SemanticHistory.relevance(0.4) == 0)
        #expect(SemanticHistory.relevance(0.53) == 45)
        #expect(SemanticHistory.relevance(0.63) == 60)
        #expect(SemanticHistory.relevance(0.8) == 70)
        #expect(!SemanticHistory.suggestCurrentTab(relevance: 45))
        #expect(SemanticHistory.suggestCurrentTab(relevance: 60))
        #expect(SemanticHistory.suggestCurrentTab(relevance: 70))
        #expect(SemanticHistory.match(keyword: 25, semantic: 0, behavior: 45) == nil)
        let semantic = SemanticHistory.match(keyword: 10, semantic: 70, behavior: 48)
        #expect(semantic?.score == 76 && semantic?.semanticOnly == true)
        let agreement = SemanticHistory.match(keyword: 60, semantic: 70, behavior: 12)
        #expect(agreement?.score == 92 && agreement?.semanticOnly == false)
        #expect(SemanticHistory.match(keyword: 76, semantic: 0, behavior: 12)?.score == 88)
        #expect(SemanticHistory.match(keyword: 76, semantic: 60, behavior: 12)?.score == 98)
    }

    @Test func twoRelatedRowsInViewAndStableOverflow() {
        let rows = ["typed", "s1", "s2", "s3", "s4", "tab", "archive", "s5"]
        #expect(SemanticHistory.limit(rows) { $0.hasPrefix("s") } == ["typed", "s1", "s2", "tab", "archive", "s3", "s4", "s5"])
        #expect(SemanticHistory.limit(Array(rows.prefix(5))) { $0.hasPrefix("s") } == ["typed", "s1", "s2"])
    }
}
