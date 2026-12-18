import OpenBrowserCore
import Foundation
import Testing

struct MCPAgentSetupTests {
    let openbrowser = MCPServerEntry(name: "openbrowser", command: "/Applications/OpenBrowser.app/Contents/MacOS/OpenBrowser",
                             args: ["--mcp", "/Users/me/Library/Application Support/OpenBrowser/mcp.sock"])
    let claude = MCPConfigFormat.json(key: "mcpServers", stdioType: true)
    let cursor = MCPConfigFormat.json(key: "mcpServers", stdioType: false)

    private func json(_ data: Data) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    // MARK: JSON agents

    @Test func addsToAMissingFileTheWayTheAgentsOwnCommandDoes() throws {
        #expect(MCPAgentSetup.state(of: openbrowser, in: nil, format: claude) == .absent)
        let data = try MCPAgentSetup.adding(openbrowser, to: nil, format: claude)
        let server = try #require((try json(data)["mcpServers"] as? [String: Any])?["openbrowser"] as? [String: Any])
        #expect(server["type"] as? String == "stdio")
        #expect(server["command"] as? String == openbrowser.command)
        #expect(server["args"] as? [String] == openbrowser.args)
        #expect(MCPAgentSetup.state(of: openbrowser, in: data, format: claude) == .current)
        // Paths keep their slashes, so the file reads like one the agent wrote.
        #expect(String(decoding: data, as: UTF8.self).contains("/Applications/OpenBrowser.app"))
        let plain = try MCPAgentSetup.adding(openbrowser, to: Data(), format: cursor)
        #expect(((try json(plain)["mcpServers"] as? [String: Any])?["openbrowser"] as? [String: Any])?["type"] == nil)
    }

    @Test func keepsTheRestOfTheFileAndOtherServers() throws {
        let existing = Data("""
        {"numStartups": 12, "theme": "dark", "flag": true,
         "mcpServers": {"other": {"command": "npx", "args": ["-y", "x"], "env": {"K": "v"}}},
         "projects": {"/a": {"allowedTools": []}}}
        """.utf8)
        let data = try MCPAgentSetup.adding(openbrowser, to: existing, format: claude)
        let root = try json(data)
        #expect(root["numStartups"] as? Int == 12)
        #expect(root["theme"] as? String == "dark")
        #expect(root["flag"] as? Bool == true)
        #expect(root["projects"] != nil)
        let servers = try #require(root["mcpServers"] as? [String: Any])
        #expect(((servers["other"] as? [String: Any])?["env"] as? [String: String]) == ["K": "v"])
        #expect(servers["openbrowser"] != nil)
    }

    @Test func movedAppIsOutdatedAndAddingAgainKeepsTheEntrysOwnKeys() throws {
        let old = Data("""
        {"mcpServers": {"openbrowser": {"command": "/Users/me/Downloads/OpenBrowser.app/Contents/MacOS/OpenBrowser",
          "args": ["--mcp", "/old.sock"], "env": {"A": "1"}}}}
        """.utf8)
        #expect(MCPAgentSetup.state(of: openbrowser, in: old, format: cursor) == .outdated)
        let data = try MCPAgentSetup.adding(openbrowser, to: old, format: cursor)
        #expect(MCPAgentSetup.state(of: openbrowser, in: data, format: cursor) == .current)
        let server = try #require((try json(data)["mcpServers"] as? [String: Any])?["openbrowser"] as? [String: Any])
        #expect(server["env"] as? [String: String] == ["A": "1"])
    }

    @Test func refusesFilesItCantEditSafely() {
        // VS Code's mcp.json may hold comments; a broken file is never overwritten.
        let comments = Data("{ // mine\n \"servers\": {} }".utf8)
        let vscode = MCPConfigFormat.json(key: "servers", stdioType: true)
        #expect(MCPAgentSetup.state(of: openbrowser, in: comments, format: vscode) == .unreadable)
        #expect(throws: (any Error).self) { try MCPAgentSetup.adding(openbrowser, to: comments, format: vscode) }
        #expect(throws: MCPAgentSetupError.notAnObject) { try MCPAgentSetup.adding(openbrowser, to: Data("[1]".utf8), format: cursor) }
        let odd = Data(#"{"mcpServers": ["openbrowser"]}"#.utf8)
        #expect(MCPAgentSetup.state(of: openbrowser, in: odd, format: cursor) == .unreadable)
        #expect(throws: MCPAgentSetupError.serversNotAnObject) { try MCPAgentSetup.adding(openbrowser, to: odd, format: cursor) }
    }

    @Test func removesOnlyOpenBrowser() throws {
        let both = try MCPAgentSetup.adding(openbrowser, to: Data(#"{"mcpServers": {"other": {"command": "x"}}}"#.utf8), format: cursor)
        let data = try MCPAgentSetup.removing("openbrowser", from: both, format: cursor)
        #expect(MCPAgentSetup.state(of: openbrowser, in: data, format: cursor) == .absent)
        #expect((try json(data)["mcpServers"] as? [String: Any])?["other"] != nil)
        #expect(try json(MCPAgentSetup.removing("openbrowser", from: nil, format: cursor)).isEmpty)
    }

    // MARK: Codex config.toml

    @Test func codexGetsItsOwnTableAppended() throws {
        let existing = Data("""
        model = "gpt-5-codex"

        [mcp_servers.other]
        command = "npx"

        """.utf8)
        let data = try MCPAgentSetup.adding(openbrowser, to: existing, format: .codexTOML)
        #expect(String(decoding: data, as: UTF8.self) == """
        model = "gpt-5-codex"

        [mcp_servers.other]
        command = "npx"

        [mcp_servers.openbrowser]
        command = "/Applications/OpenBrowser.app/Contents/MacOS/OpenBrowser"
        args = ["--mcp", "/Users/me/Library/Application Support/OpenBrowser/mcp.sock"]

        """)
        #expect(MCPAgentSetup.state(of: openbrowser, in: data, format: .codexTOML) == .current)
        #expect(String(decoding: try MCPAgentSetup.adding(openbrowser, to: nil, format: .codexTOML), as: UTF8.self).hasPrefix("[mcp_servers.openbrowser]\n"))
    }

    @Test func codexUpdateRewritesCommandAndArgsOnly() throws {
        let old = Data("""
        [mcp_servers."openbrowser"]
        command = '/Old/OpenBrowser.app/Contents/MacOS/OpenBrowser'
        args = [
          "--mcp",
          "/old.sock",
        ]
        startup_timeout_sec = 20

        [mcp_servers.openbrowser.env]
        A = "1"

        [profiles.fast]
        model = "x"
        """.utf8)
        #expect(MCPAgentSetup.state(of: openbrowser, in: old, format: .codexTOML) == .outdated)
        let data = try MCPAgentSetup.adding(openbrowser, to: old, format: .codexTOML)
        #expect(String(decoding: data, as: UTF8.self) == """
        [mcp_servers."openbrowser"]
        command = "/Applications/OpenBrowser.app/Contents/MacOS/OpenBrowser"
        args = ["--mcp", "/Users/me/Library/Application Support/OpenBrowser/mcp.sock"]
        startup_timeout_sec = 20

        [mcp_servers.openbrowser.env]
        A = "1"

        [profiles.fast]
        model = "x"

        """)
        #expect(MCPAgentSetup.state(of: openbrowser, in: data, format: .codexTOML) == .current)
    }

    @Test func codexFindsAQuotedHeaderWithACommentAfterIt() throws {
        let old = Data("""
        [mcp_servers."openbrowser"] # OpenBrowser's browser
        command = "/Old/OpenBrowser.app/Contents/MacOS/OpenBrowser"
        args = ["--mcp", "/old.sock"]

        [mcp_servers."openbrowser".env] # set by hand
        A = "1"

        [mcp_servers."c#ra"]
        command = "o"
        """.utf8)
        #expect(MCPAgentSetup.state(of: openbrowser, in: old, format: .codexTOML) == .outdated)
        let data = try MCPAgentSetup.adding(openbrowser, to: old, format: .codexTOML)
        #expect(String(decoding: data, as: UTF8.self) == """
        [mcp_servers."openbrowser"] # OpenBrowser's browser
        command = "/Applications/OpenBrowser.app/Contents/MacOS/OpenBrowser"
        args = ["--mcp", "/Users/me/Library/Application Support/OpenBrowser/mcp.sock"]

        [mcp_servers."openbrowser".env] # set by hand
        A = "1"

        [mcp_servers."c#ra"]
        command = "o"

        """)
        #expect(MCPAgentSetup.state(of: openbrowser, in: data, format: .codexTOML) == .current)
        #expect(String(decoding: try MCPAgentSetup.removing("openbrowser", from: data, format: .codexTOML), as: UTF8.self) == """
        [mcp_servers."c#ra"]
        command = "o"

        """)
    }

    @Test func codexReadsMultiLineArgsAndEscapes() {
        let entry = MCPServerEntry(name: "openbrowser", command: #"/A "quoted"\OpenBrowser"#, args: ["--mcp", "/s.sock"])
        let file = Data(#"""
        [mcp_servers.openbrowser]
        command = "/A \"quoted\"\\OpenBrowser"
        args = [
          "--mcp", # the socket follows
          '/s.sock',
        ]
        """#.utf8)
        #expect(MCPAgentSetup.state(of: entry, in: file, format: .codexTOML) == .current)
    }

    @Test func codexUpdateSkipsClosingBracketsInsideStringLiteralsAndComments() throws {
        let old = Data(#"""
        [mcp_servers.openbrowser]
        command = "/tmp/openbrowser/[wip/OpenBrowser"
        args = [
          "--mcp", # ignore ] in comment
          '/tmp/openbrowser/[literal]/mcp.sock',
          "/tmp/openbrowser/\"[escaped]\"\\]/mcp.sock",
        ]
        startup_timeout_sec = 20

        [profiles.fast]
        model = "x"
        """#.utf8)
        #expect(MCPAgentSetup.state(of: openbrowser, in: old, format: .codexTOML) == .outdated)
        let data = try MCPAgentSetup.adding(openbrowser, to: old, format: .codexTOML)
        #expect(String(decoding: data, as: UTF8.self) == """
        [mcp_servers.openbrowser]
        command = "/Applications/OpenBrowser.app/Contents/MacOS/OpenBrowser"
        args = ["--mcp", "\(openbrowser.args[1])"]
        startup_timeout_sec = 20

        [profiles.fast]
        model = "x"

        """)
        #expect(MCPAgentSetup.state(of: openbrowser, in: data, format: .codexTOML) == .current)

        // First line of a multi-line array containing `]` inside a string literal (and nested brackets) still skips to its real `]`.
        let inlineStart = Data(#"""
        [mcp_servers.openbrowser]
        command = "/Old/OpenBrowser"
        args = ["/tmp/openbrowser/[first]/mcp.sock",
          ["nested"],
          '--second',
        ]
        enabled = true

        [mcp_servers.other]
        command = "npx"
        """#.utf8)
        #expect(MCPAgentSetup.state(of: openbrowser, in: inlineStart, format: .codexTOML) == .outdated)
        let updated = try MCPAgentSetup.adding(openbrowser, to: inlineStart, format: .codexTOML)
        #expect(String(decoding: updated, as: UTF8.self) == """
        [mcp_servers.openbrowser]
        command = "/Applications/OpenBrowser.app/Contents/MacOS/OpenBrowser"
        args = ["--mcp", "\(openbrowser.args[1])"]
        enabled = true

        [mcp_servers.other]
        command = "npx"

        """)
        #expect(MCPAgentSetup.state(of: openbrowser, in: updated, format: .codexTOML) == .current)
    }

    @Test func codexRemovesTheTableAndItsSubtables() throws {
        let file = Data("""
        model = "x"

        [mcp_servers.openbrowser]
        command = "c"

        [mcp_servers.openbrowser.env]
        A = "1"

        [mcp_servers.other]
        command = "o"
        """.utf8)
        let data = try MCPAgentSetup.removing("openbrowser", from: file, format: .codexTOML)
        #expect(String(decoding: data, as: UTF8.self) == """
        model = "x"

        [mcp_servers.other]
        command = "o"

        """)
        #expect(MCPAgentSetup.state(of: openbrowser, in: data, format: .codexTOML) == .absent)
    }

    @Test func codexInlineDefinitionsAreLeftAlone() {
        let inline = Data("""
        [mcp_servers]
        openbrowser = { command = "c", args = [] }
        """.utf8)
        let dotted = Data(#"mcp_servers.openbrowser.command = "c""#.utf8)
        for file in [inline, dotted] {
            #expect(MCPAgentSetup.state(of: openbrowser, in: file, format: .codexTOML) == .unreadable)
            #expect(throws: MCPAgentSetupError.definedInline) { try MCPAgentSetup.adding(openbrowser, to: file, format: .codexTOML) }
        }
        // Another server's table under the same parent is fine.
        let other = Data("[mcp_servers]\ncrab = { command = \"c\" }\n".utf8)
        #expect(MCPAgentSetup.state(of: openbrowser, in: other, format: .codexTOML) == .absent)
    }

    // MARK: Agents

    @Test func tilesAreTheSixMostUsedAgents() {
        #expect(MCPAgentSetup.agents.filter(\.popular).map(\.name) == ["Claude Code", "Claude Cowork", "Codex", "Cursor", "T3 Code", "Conductor"])
        #expect(Set(MCPAgentSetup.agents.map(\.id)).count == MCPAgentSetup.agents.count)
    }

    @Test func agentsThatRunOthersWriteOnlyTheFilesInUse() throws {
        let t3 = try #require(MCPAgentSetup.agents.first { $0.id == "t3-code" })
        // Codex has never run here: only Claude Code's file (in the home folder) is written.
        #expect(MCPAgentSetup.targets(for: t3, folderExists: { $0.isEmpty }).map(\.path) == [".claude.json"])
        #expect(MCPAgentSetup.targets(for: t3, folderExists: { _ in true }).count == 2)
        #expect(t3.apps.contains("T3 Code (Beta)"))
        #expect(t3.apps.contains("T3 Code (Nightly)"))
        // A single-file agent is written even before its folder exists.
        let cursor = try #require(MCPAgentSetup.agents.first { $0.id == "cursor" })
        #expect(MCPAgentSetup.targets(for: cursor, folderExists: { _ in false }).map(\.path) == [".cursor/mcp.json"])
    }

    @Test func anAgentIsAddedWhenEveryFileIs() {
        #expect(MCPAgentSetup.combined([.current, .current]) == .current)
        #expect(MCPAgentSetup.combined([.current, .absent]) == .outdated)
        #expect(MCPAgentSetup.combined([.absent, .absent]) == .absent)
        #expect(MCPAgentSetup.combined([.current, .unreadable]) == .unreadable)
        #expect(MCPAgentSetup.combined([]) == .absent)
    }

    @Test func copiedConfigurationUsesEntryNameAndUnescapedSlashes() throws {
        let releaseText = MCPAgentSetup.configurationJSON(for: openbrowser)
        #expect(!releaseText.contains("\\/"))
        #expect(releaseText.contains("/Applications/OpenBrowser.app/Contents/MacOS/OpenBrowser"))
        #expect(releaseText.contains(openbrowser.args[1]))
        let releaseServers = try #require(try json(Data(releaseText.utf8))["mcpServers"] as? [String: Any])
        let releaseEntry = try #require(releaseServers["openbrowser"] as? [String: Any])
        #expect(releaseEntry["command"] as? String == openbrowser.command)
        #expect(releaseEntry["args"] as? [String] == openbrowser.args)

        let dev = MCPServerEntry(name: "openbrowser-dev",
                                 command: "/Applications/OpenBrowser Dev.app/Contents/MacOS/OpenBrowser",
                                 args: ["--mcp", "/tmp/openbrowser-dev/mcp.sock"])
        let devText = MCPAgentSetup.configurationJSON(for: dev)
        #expect(!devText.contains("\\/"))
        #expect(devText.contains("/Applications/OpenBrowser Dev.app/Contents/MacOS/OpenBrowser"))
        let devServers = try #require(try json(Data(devText.utf8))["mcpServers"] as? [String: Any])
        #expect(devServers["openbrowser"] == nil)
        let devEntry = try #require(devServers["openbrowser-dev"] as? [String: Any])
        #expect(devEntry["command"] as? String == dev.command)
        #expect(devEntry["args"] as? [String] == dev.args)
    }
}
