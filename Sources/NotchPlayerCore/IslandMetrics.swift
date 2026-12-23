import AppKit

/// The open card's fixed metrics, shared by the view that draws it and the
/// window that has to fit it.
enum IslandCardMetrics {
    /// The card's padding inside the island.
    static let padding: CGFloat = 14
    /// Between the top row, the times and the transport.
    static let spacing: CGFloat = 12
    /// Between the card and the page switcher under it.
    static let switcherGap: CGFloat = 6
    /// The times row and the transport under the cover.
    static let timesHeight: CGFloat = 12
    static let transportHeight: CGFloat = 22

    /// Everything the card draws under the cover.
    static var belowCover: CGFloat { spacing * 2 + timesHeight + transportHeight }
    /// The page switcher under the card, where there is no notch band.
    static var switcherUnderCard: CGFloat { switcherGap + IslandPageSwitcher.height }
}

enum ScreenChoice {
    /// The island belongs to the display with a notch when there is one, so it
    /// does not follow whichever window happens to be key on another screen.
    static func preferred() -> NSScreen? {
        if let notched = NSScreen.screens.first(where: { IslandMetrics.notchWidth(for: $0) != nil }) {
            return notched
        }
        return NSScreen.main ?? NSScreen.screens.first
    }
}

/// Pure geometry: where the island sits and how big it is in each state.
struct IslandMetrics {
    let screenFrame: NSRect
    let safeTop: CGFloat
    let notchWidth: CGFloat?
    let shape: IslandShape
    let cover: CoverSize
    let topY: CGFloat
    /// How much of the island window sits behind the physical notch. The
    /// content is drawn below this band, so the notch never hides it.
    let notchHeight: CGFloat
    /// Transparent margin either side of the collapsed bar, so the island can
    /// be hovered even though the physical notch has no pixels. It only
    /// reaches the hidden leftmost menu-bar slot, not the items beside it.
    static let hoverInset: CGFloat = 30

    static func notchWidth(for screen: NSScreen) -> CGFloat? {
        guard screen.safeAreaInsets.top > 0 else { return nil }
        let left = screen.auxiliaryTopLeftArea?.width ?? 0
        let right = screen.auxiliaryTopRightArea?.width ?? 0
        let width = screen.frame.width - left - right
        guard width > 80, width < 400 else { return nil }
        return width
    }

    init(screen: NSScreen, shape: IslandShape, cover: CoverSize = .small) {
        let notch = IslandMetrics.notchWidth(for: screen)
        screenFrame = screen.frame
        safeTop = screen.safeAreaInsets.top
        notchWidth = notch
        self.shape = shape
        self.cover = cover
        notchHeight = shape == .classic && notch != nil ? max(screen.safeAreaInsets.top, 24) : 0

        switch shape {
        case .classic:
            topY = screen.frame.maxY + 1
        case .floating:
            topY = screen.visibleFrame.maxY - 6
        }
    }

    /// True when the page switcher sits in the notch band rather than under
    /// the card: a classic island with no band has to keep it under the card.
    /// The view and the window read one rule, or the card overflows.
    static func switcherInBand(notchHeight: CGFloat) -> Bool {
        notchHeight > 0
    }

    func frame(for mode: IslandMode) -> NSRect {
        let collapsedWidth: CGFloat
        let collapsedHeight: CGFloat

        switch shape {
        case .classic:
            collapsedWidth = notchWidth ?? 220
            collapsedHeight = max(safeTop, 24)
        case .floating:
            collapsedWidth = 172
            collapsedHeight = 30
        }

        let inset = shape == .classic ? IslandMetrics.hoverInset : 0
        let size: CGSize
        switch mode {
        case .collapsed:
            size = CGSize(width: collapsedWidth + 2 * inset, height: collapsedHeight)
        case .peek:
            size = CGSize(width: max(collapsedWidth, 330), height: max(collapsedHeight, notchHeight + 42))
        case .moment:
            size = CGSize(width: max(collapsedWidth, 330), height: max(collapsedHeight, notchHeight + 52))
        case .open:
            // Sized to the card: the cover, the times row and the transport,
            // plus the page switcher where it sits under the card.
            let switcher = IslandMetrics.switcherInBand(notchHeight: notchHeight)
                ? 0
                : IslandCardMetrics.switcherUnderCard
            size = CGSize(
                width: 404,
                height: notchHeight + IslandCardMetrics.padding * 2
                    + cover.artSide + IslandCardMetrics.belowCover + switcher
            )
        }

        return NSRect(
            x: screenFrame.midX - size.width / 2,
            y: topY - size.height,
            width: size.width,
            height: size.height
        )
    }
}
