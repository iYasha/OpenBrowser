import OpenBrowserCore
import Testing

struct MCPAgentLaunchActivationTests {
    /// An OpenBrowser an agent's bridge opened hidden doesn't come to the front, which unhid its window (#1570).
    @Test(Upstream.issue(1570)) func agentLaunchStaysHidden() {
        #expect(!MCPAgentLaunch.activatesAtLaunch(environment: [MCPAgentLaunch.environmentKey: "1"], measured: false, autoUpdate: false))
        #expect(MCPAgentLaunch.activatesAtLaunch(environment: [:], measured: false, autoUpdate: false))
        #expect(MCPAgentLaunch.activatesAtLaunch(environment: [MCPAgentLaunch.environmentKey: "0"], measured: false, autoUpdate: false))
    }

    @Test func measuredAndUpdateLaunchesStayBehind() {
        #expect(!MCPAgentLaunch.activatesAtLaunch(environment: [:], measured: true, autoUpdate: false))
        #expect(!MCPAgentLaunch.activatesAtLaunch(environment: [:], measured: false, autoUpdate: true))
    }

    /// OpenBrowser restarting itself (an update, an import that needs Chromium started again) is the user's OpenBrowser by then: a copy an
    /// agent opened on its own data folder comes back without the agent's mark, so it isn't hidden nor quit with no agent.
    @Test func aRelaunchIsNoLongerTheAgents() {
        let env = [MCPAgentLaunch.environmentKey: "1", "OPENBROWSER_DATA_DIR": "/tmp/agent-openbrowser", "PATH": "/usr/bin"]
        let next = MCPAgentLaunch.relaunchEnvironment(env)
        #expect(next[MCPAgentLaunch.environmentKey] == nil)
        #expect(next["OPENBROWSER_DATA_DIR"] == "/tmp/agent-openbrowser" && next["PATH"] == "/usr/bin", "the rest kept, the data folder too")
        #expect(MCPAgentLaunch.activatesAtLaunch(environment: next, measured: false, autoUpdate: false))
    }
}
