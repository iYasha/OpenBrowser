import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// A link group includes the current favicon's site. Ordinary groups still request just one emoji.
@MainActor
protocol GroupEmojiModel {
    func icon(titles: [String], faviconSite: String?) async -> GroupEmoji.Choice?
}

/// The Mac's own Apple Intelligence model, as Tidy Tab Titles asks it: one fresh session, greedy, and the answer's first
/// emoji (`GroupEmoji.emoji(in:)`). Nothing leaves the Mac.
struct AppleIntelligenceGroupEmoji: GroupEmojiModel {
    func icon(titles: [String], faviconSite: String?) async -> GroupEmoji.Choice? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            do {
                let options = GenerationOptions(sampling: .greedy, maximumResponseTokens: GroupEmoji.responseTokenLimit)
                if let faviconSite {
                    let session = LanguageModelSession(instructions: GroupEmoji.linkInstructions)
                    let prompt = GroupEmoji.prompt(titles: titles, faviconSite: faviconSite)
                    let answer = try await session.respond(to: prompt, generating: LinkGroupIconAnswer.self, options: options)
                    return GroupEmoji.linkChoice(keepFavicon: answer.content.keepFavicon, emoji: answer.content.emoji)
                }
                let session = LanguageModelSession(instructions: GroupEmoji.instructions)
                let answer = try await session.respond(to: GroupEmoji.prompt(titles: titles), generating: GroupEmojiAnswer.self, options: options)
                return GroupEmoji.emoji(in: answer.content.emoji).map(GroupEmoji.Choice.emoji)
            } catch {
                if !Task.isCancelled { OpenBrowserLog.note("Group emoji: model generation failed") }
                return nil
            }
        }
        #endif
        return nil
    }
}

/// Exercise both decisions in browser scenarios without using the number of sites as a rule.
struct FakeGroupEmoji: GroupEmojiModel {
    func icon(titles: [String], faviconSite: String?) async -> GroupEmoji.Choice? {
        guard let first = titles.first else { return nil }
        if faviconSite != nil, first.hasPrefix("Fixture source (") { return .favicon }
        return .emoji("🧭")
    }
}

#if canImport(FoundationModels)
@available(macOS 26.0, *)
@Generable
struct LinkGroupIconAnswer {
    @Guide(description: "True to keep the current website icon, false to use a topic emoji")
    var keepFavicon: Bool
    @Guide(description: "One emoji for the shared topic, or an empty string when keeping the favicon")
    var emoji: String
}

@available(macOS 26.0, *)
@Generable
struct GroupEmojiAnswer {
    @Guide(description: "One emoji that fits the tab titles")
    var emoji: String
}
#endif
