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
    /// How long a headphone moment stays before the island collapses.
    static let momentDuration: TimeInterval = 3.2

    private let player: NowPlayingService
    private let settings: AppSettings
    private var cancellables: Set<AnyCancellable> = []
    private var screenToken: NSObjectProtocol?
    private var momentTask: Task<Void, Never>?

    init(
        player: NowPlayingService,
        settings: AppSettings,
        lyrics: LyricsService,
        headphones: HeadphonesMonitor? = nil
    ) {
        self.player = player
        self.settings = settings
        let headphones = headphones ?? HeadphonesMonitor()

        let view = IslandView(
            player: player,
            settings: settings,
            state: state,
            lyrics: lyrics,
            headphones: headphones
        )
        panel = IslandPanel(rootView: view)

        state.$mode
            .dropFirst()
            .sink { [weak self] mode in
                // Collapsing returns the island to the player card, so the next
                // hover always shows what is playing rather than a stale page.
                if case .collapsed = mode { self?.state.page = .nowPlaying }
                if mode != .moment {
                    self?.momentTask?.cancel()
                    self?.momentTask = nil
                    self?.state.moment = nil
                }
                self?.apply(mode: mode, animated: true)
            }
            .store(in: &cancellables)

        // A new pair of headphones shows in the island for a moment, unless
        // the page turned that off or the player is already open. A disconnect
        // ends a moment that is still showing.
        headphones.$connectionEvent
            .sink { [weak self] event in
                guard let self else { return }
                if let event {
                    self.presentMoment(event)
                } else if self.state.mode == .moment {
                    self.state.mode = .collapsed
                }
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

    /// Read by the checks: what the island is showing now.
    var mode: IslandMode { state.mode }
    var momentDevice: HeadphonesDevice? { state.moment?.device }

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

    private func presentMoment(_ event: HeadphonesConnectionEvent) {
        guard settings.headphonesMoment else { return }
        // The player card already owns the island; a moment would cover it.
        guard state.mode != .open else { return }
        let alreadyShowing = state.mode == .moment && state.moment?.id == event.id
        state.moment = event
        guard !alreadyShowing else { return }
        state.mode = .moment
        momentTask?.cancel()
        momentTask = Task { [weak self] in
            try? await Task.sleep(
                nanoseconds: UInt64(Self.momentDuration * 1_000_000_000)
            )
            guard !Task.isCancelled, let self, self.state.mode == .moment else { return }
            self.state.mode = .collapsed
        }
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
