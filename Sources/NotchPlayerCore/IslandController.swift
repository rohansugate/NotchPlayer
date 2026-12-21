import AppKit
import SwiftUI
import Combine
import QuartzCore

@MainActor
final class IslandController {
    private let panel: IslandPanel
    private let state = IslandState()

    /// Whether the card is open, so the menu's one Show/Hide entry can name
    /// what it will do.
    var isOpen: Bool { state.mode == .open }
    private let player: NowPlayingService
    private let settings: AppSettings
    private var cancellables: Set<AnyCancellable> = []
    private var screenToken: NSObjectProtocol?

    init(player: NowPlayingService, settings: AppSettings, lyrics: LyricsService) {
        self.player = player
        self.settings = settings

        let view = IslandView(player: player, settings: settings, state: state, lyrics: lyrics)
        panel = IslandPanel(rootView: view)

        state.$mode
            .dropFirst()
            .sink { [weak self] mode in
                // Collapsing returns the island to the player card, so the next
                // hover always shows what is playing rather than a stale page.
                if case .collapsed = mode { self?.state.page = .nowPlaying }
                self?.apply(mode: mode, animated: true)
            }
            .store(in: &cancellables)

        settings.$islandShape
            .dropFirst()
            .sink { [weak self] shape in
                guard let self else { return }
                self.state.mode = .collapsed
                // The publisher emits in willSet: `settings.islandShape` is
                // still the previous shape here, so pass the new one in.
                self.apply(mode: .collapsed, animated: true, shape: shape)
            }
            .store(in: &cancellables)

        // The open card's height follows the cover, so a Dashboard change has
        // to resize the panel even while it is open.
        settings.$coverSize
            .dropFirst()
            .sink { [weak self] cover in
                guard let self else { return }
                // The publisher emits in willSet: pass the new cover in rather
                // than reading the previous one still stored.
                self.apply(mode: self.state.mode, animated: false, cover: cover)
            }
            .store(in: &cancellables)

        screenToken = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.apply(mode: self.state.mode, animated: false)
            }
        }

        apply(mode: .collapsed, animated: false)
    }

    func show() {
        apply(mode: .collapsed, animated: false)
        panel.orderFrontRegardless()
    }

    /// The panel's frame; the selftest checks the Dashboard shape switch.
    var frame: NSRect { panel.frame }

    /// Tears down the selftest's throwaway panel once it has been measured.
    func hide() {
        panel.orderOut(nil)
    }

    /// Used by the status menu's Hide Notch: collapses the open card, which a
    /// stray click no longer does.
    func close() {
        state.mode = .collapsed
    }

    /// Used by the status menu's Show Notch and by `--demo`: opens the island
    /// on a page without hunting for the notch's hover.
    func open(_ page: IslandPage) {
        state.page = page
        state.mode = .open
    }

    private func apply(
        mode: IslandMode,
        animated: Bool,
        shape: IslandShape? = nil,
        cover: CoverSize? = nil
    ) {
        guard let screen = ScreenChoice.preferred() else { return }
        let metrics = IslandMetrics(
            screen: screen,
            shape: shape ?? settings.islandShape,
            cover: cover ?? settings.coverSize
        )
        state.notchInset = metrics.notchHeight
        let target = metrics.frame(for: mode)

        guard animated else {
            panel.setFrame(target, display: true)
            return
        }

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.28
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            panel.animator().setFrame(target, display: true)
        }
    }
}
