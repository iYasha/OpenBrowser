import CoreGraphics

/// The sidebar's shapes beyond its rows and favorite tiles, each at Arc's corner, all scaled by Settings ▸ Design ▸ Sidebar ▸
/// Tab size ▸ Corners (`CornerRoundness`) as the rows and tiles are (UI audit A1, Ivan, 19 Dec 2026). The slider promises
/// one share of Arc's corners for every shape, but these kept fixed corners, so 0 % left a sidebar of square tabs with
/// round buttons and a round search field. At 0 % every one is square, at Arc's 100 % each is exactly what it was, and at
/// 200 % each is twice Arc's, never past a capsule on a shape whose height is given.
public struct SidebarCorners: Equatable, Sendable {
    public enum Shape: String, CaseIterable, Sendable {
        /// The space's name row: its hover and drop fill (Arc's 12 pt, as the tab fill).
        case header
        /// Every hover square in the sidebar: the header's and dock's buttons, a row's ✕ and mute, the player's buttons.
        /// Arc 1.177 measured 6 pt continuous on the Sidebar toggle, Library, plus, the dock and a pane's close fill
        /// (docs/arc-reverse-engineering.md, "Sidebar corner curves"); the rows' 7 pt was OpenBrowser's own.
        case button
        /// The URL field's accessories: pinned extensions and the buttons beside them.
        case accessory
        /// The player card under the tabs (Now Playing's tray style).
        case player
        /// The "Add to Favorites" strip a drag opens under the favorites.
        case dropStrip
        /// The badge a folder or split shows while a drop would go into it: a capsule at Arc's roundness.
        case dropBadge
        /// Favorites' empty card ("Drag to add Favorites"), where the first tile would be.
        case emptyCard
        /// The Library's search field and Filter button.
        case libraryField
    }

    /// Each shape's corner at Arc's roundness, in points.
    public static func arc(_ shape: Shape) -> CGFloat {
        switch shape {
        case .header: 12
        case .button: 6
        case .accessory: 9
        case .player: 6
        case .dropStrip: 10
        case .dropBadge: 11
        case .emptyCard: 12
        case .libraryField: 12
        }
    }

    public let roundness: CornerRoundness

    public init(roundness: CornerRoundness = .arc) {
        self.roundness = roundness
    }

    /// The shape's corner at this roundness, on a shape whose shorter side is `side` (`CornerRoundness.radius`).
    public func radius(_ shape: Shape, side: CGFloat = .greatestFiniteMagnitude) -> CGFloat {
        roundness.radius(arc: Self.arc(shape), side: side)
    }
}
