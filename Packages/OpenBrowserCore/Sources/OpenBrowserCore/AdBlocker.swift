/// Settings ▸ Privacy ▸ Ad blocker (not in Arc): OpenBrowser's own lists (BlockLists), or uBlock Origin. Never both on a page.
public enum AdBlocker: String, Codable, CaseIterable, Sendable {
    case openbrowser, uBlockOrigin

    /// Which blocker a page gets with this choice. uBlock Origin can't run in Safari's engine, so pages there keep
    /// OpenBrowser's lists.
    public func blocker(on engine: PageEngine) -> AdBlocker { engine == .webKit ? .openbrowser : self }
}
