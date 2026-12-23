import SwiftUI
import Combine

enum IslandMode {
    case collapsed, peek, open, moment
}

/// The open island is paged, like the reference: the player card and the lyric
/// card share the same panel.
enum IslandPage {
    case nowPlaying, lyrics
}

@MainActor
final class IslandState: ObservableObject {
    @Published var mode: IslandMode = .collapsed
    @Published var page: IslandPage = .nowPlaying
    /// How much of the island window sits behind the physical notch. The
    /// controller publishes it, so the window and its content always agree.
    @Published var notchInset: CGFloat = 0
    /// The headphones moment showing now, if any.
    @Published var moment: HeadphonesConnectionEvent?

    /// The view's hover: it peeks, and an open card stays open so it can be
    /// read with the mouse away. A peek collapses when the pointer leaves.
    func hover(_ inside: Bool, demo: Bool) {
        if inside {
            if mode == .collapsed || mode == .moment { mode = .peek }
        } else if mode == .peek, !demo {
            mode = .collapsed
        }
    }

    /// The view's tap: taps on the open card belong to its transport
    /// buttons, so only a closed island opens on a tap.
    func tap() {
        if mode != .open { mode = .open }
    }
}
