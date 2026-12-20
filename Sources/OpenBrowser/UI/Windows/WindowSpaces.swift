import AppKit

/// The kind of Space a window is on, read from the WindowServer (private `CGSCopySpacesForWindows` and
/// `CGSSpaceGetType`): `isOnActiveSpace` only says whether it is the one in front. Unknown if the API is gone.
@MainActor
enum WindowSpaces {
    private typealias MainConnection = @convention(c) () -> Int32
    private typealias SpacesForWindows = @convention(c) (Int32, Int32, CFArray) -> Unmanaged<CFArray>?
    private typealias SpaceType = @convention(c) (Int32, UInt64) -> Int32
    private static func symbol<T>(_ name: String, as: T.Type) -> T? {
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: T.self) }   // RTLD_DEFAULT
    }
    private static let connection = symbol("CGSMainConnectionID", as: MainConnection.self)
    private static let spacesForWindows = symbol("CGSCopySpacesForWindows", as: SpacesForWindows.self)
    private static let spaceType = symbol("CGSSpaceGetType", as: SpaceType.self)

    private typealias ManagedSpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
    private static let managedSpaces = symbol("CGSCopyManagedDisplaySpaces", as: ManagedSpaces.self)

    /// How many full-screen Spaces the displays have, OpenBrowser's and other apps', from the WindowServer's list
    /// (type 4); nil if the API is gone. A window closed in full screen left its Space behind, black, in Mission
    /// Control (#1238): this counts it.
    static func fullScreenSpaceCount() -> Int? {
        guard let connection, let managedSpaces,
              let displays = managedSpaces(connection())?.takeRetainedValue() as? [[String: Any]] else { return nil }
        return displays.reduce(0) { n, d in
            n + ((d["Spaces"] as? [[String: Any]]) ?? []).filter { ($0["type"] as? Int) == 4 }.count
        }
    }

    private static func spaces(of number: Int) -> [NSNumber] {
        guard let connection, let spacesForWindows, number > 0 else { return [] }
        return spacesForWindows(connection(), 7, [number] as CFArray)?.takeRetainedValue() as? [NSNumber] ?? []
    }

    private static func kind(of ids: [NSNumber]) -> LittleWindowActivation.Space {
        guard let connection, let spaceType else { return .unknown }
        let cid = connection()
        return LittleWindowActivation.space(types: ids.map { spaceType(cid, $0.uint64Value) })
    }

    static func space(of window: NSWindow) -> LittleWindowActivation.Space {
        kind(of: spaces(of: window.windowNumber))
    }

    /// Split View can have no owner pid. Match a visible window of the sender by Space ID
    /// so a full-screen window on another display doesn't count.
    static func sharedSpace(of window: NSWindow, with pid: pid_t) -> LittleWindowActivation.Space? {
        let ids = spaces(of: window.windowNumber)
        guard window.isOnActiveSpace, ids.count == 1, StackedWindow.onScreen().contains(where: {
            $0.pid == pid && $0.layer == 0 && spaces(of: $0.number) == ids
        }) else { return nil }
        return kind(of: ids)
    }
}
