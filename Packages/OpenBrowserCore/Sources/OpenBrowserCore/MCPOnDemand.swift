import Foundation

/// An agent's bridge (`OpenBrowser --mcp`) that finds no OpenBrowser listening opens OpenBrowser only when the agent first calls a tool (GitHub
/// #1570). Claude Code starts every stdio MCP server with each session, whether the session uses OpenBrowser or not, so a bridge
/// that opened OpenBrowser at once had OpenBrowser open by itself for every agent session, all day under an agent orchestrator. Until a
/// tools/call, an MCPSession of the bridge's own answers initialize, ping and tools/list as the OpenBrowser it would open does,
/// with the tools the user turned off (`disabledTools`, from that OpenBrowser's mcp.json) left out. When a call needs OpenBrowser, the
/// lines that set up the session (initialize and the notifications) go to OpenBrowser first, then the call; OpenBrowser's answers to the
/// replayed requests are left out (`replayAnswers`), since the agent has its answers already.
@MainActor
public final class MCPOnDemand {
    public enum Step: Equatable, Sendable {
        /// Answered here: the line for the agent, nil for none (a notification).
        case answered(Data?)
        /// The line needs OpenBrowser: once connected, send `replay`, then the line. `replayAnswers` are the ids (as
        /// answerID gives them) of the replayed requests, whose answers from OpenBrowser the agent doesn't get again.
        case needsOpenBrowser(replay: [Data], replayAnswers: [String])
    }

    private let session = MCPSession()
    private var replay: [Data] = []
    private var replayAnswers: [String] = []

    public init(disabledTools: Set<String>) {
        session.disabledTools = { disabledTools }
    }

    /// What the bridge does with `line` from the agent while no OpenBrowser is connected.
    public func receive(_ line: Data) -> Step {
        let request = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any]
        let method = request?["method"] as? String
        if method == "tools/call" { return .needsOpenBrowser(replay: replay, replayAnswers: replayAnswers) }
        if let method, method == "initialize" || request?["id"] == nil {
            replay.append(line)
            if let id = request?["id"], let key = Self.key(id) { replayAnswers.append(key) }
        }
        var answer: Data?
        session.receive(line, perform: { _, _, _ in }, completion: { answer = $0 })
        return .answered(answer)
    }

    /// The id a line from OpenBrowser answers, in the form replayAnswers holds; nil for a line that answers no request.
    public nonisolated static func answerID(_ line: Data) -> String? {
        guard let reply = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any], reply["method"] == nil,
              let id = reply["id"], !(id is NSNull) else { return nil }
        return key(id)
    }

    /// The answer to the tool call `line` when OpenBrowser can't be reached: the call fails with `message`, and the session goes
    /// on, so the agent's next call tries again.
    public nonisolated static func failedCall(_ line: Data, message: String) -> Data? {
        let request = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any]
        let id = request?["id"].flatMap { $0 is NSNull ? nil : $0 } ?? NSNull()
        return try? JSONSerialization.data(withJSONObject: MCPProtocol.result(id: id, value: MCPProtocol.content(message, failed: true)),
                                           options: [.sortedKeys])
    }

    /// The tools the user turned off, from the mcp.json of the OpenBrowser the bridge opens (`settings`, nil when it has none).
    public nonisolated static func disabledTools(settings: Data?) -> Set<String> {
        MCPSettings.decode(settings).disabledTools
    }

    private nonisolated static func key(_ id: Any) -> String? {
        (try? JSONSerialization.data(withJSONObject: id, options: [.fragmentsAllowed])).map { String(decoding: $0, as: UTF8.self) }
    }
}
