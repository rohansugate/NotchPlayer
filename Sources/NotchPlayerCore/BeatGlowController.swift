import AppKit
import Combine
import SwiftUI

/// Owns the edge light: one borderless panel per display, and the audio
/// listener that drives it. The panels sit at the same layer as the lyrics
/// stage — above the wallpaper, below the desktop icons and every window — so
/// the glow is part of the desktop and never blocks a click.
@MainActor
final class BeatGlowController: ObservableObject {
    @Published private(set) var status: BeatListener.Status = .off
    /// The light's colour for the current song: the album's main colour, or
    /// the hot pink when there is no artwork. The Dashboard's cards read the
    /// same value, so a preview cannot show a different colour from the screen.
    @Published private(set) var tint: Color

    let signal: BeatSignal

    private let settings: AppSettings
    private let player: NowPlayingService
    private var listener: BeatListener?
    private var windows: [NSPanel] = []
    private var cancellables: Set<AnyCancellable> = []
    private var started = false

    init(settings: AppSettings, player: NowPlayingService) {
        self.settings = settings
        self.player = player
        tint = BeatGlowLook.tint(for: player.track)
        signal = BeatSignal()

        // A new song brings a new cover colour to the light.
        player.$track
            .receive(on: DispatchQueue.main)
            .sink { [weak self] track in
                self?.applyTint(for: track)
            }
            .store(in: &cancellables)

        settings.$beatGlowEnabled
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in
                self?.apply(enabled)
            }
            .store(in: &cancellables)

        // Picking a style is the picker's promise that the screen flashes.
        settings.$beatGlowStyle
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.settings.beatGlowEnabled else { return }
                self.rebuildWindows()
                self.signal.triggerFlash()
            }
            .store(in: &cancellables)

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.settings.beatGlowEnabled else { return }
                self.rebuildWindows()
            }
        }
    }

    /// Applies the stored choice once, at launch. The panels stay up while the
    /// switch is on, whether or not the Dashboard is open.
    func start() {
        guard !started else { return }
        started = true
        apply(settings.beatGlowEnabled)
    }

    func retry() {
        listener?.retry()
    }

    /// The stage's layer, read by the checks: the light belongs on the
    /// desktop, under the icons, not over the user's apps.
    nonisolated static var level: NSWindow.Level {
        NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
    }

    private func apply(_ enabled: Bool) {
        guard enabled else {
            listener?.stop()
            listener = nil
            status = .off
            for window in windows { window.orderOut(nil) }
            windows.removeAll()
            return
        }

        if listener == nil {
            let listener = BeatListener(signal: signal, player: player)
            listener.onStatus = { [weak self] status in
                guard let self, self.status != status else { return }
                self.status = status
            }
            self.listener = listener
            listener.start()
        }
        rebuildWindows()
        signal.triggerFlash()
    }

    /// One panel per display, sized to the part of the screen the menu bar and
    /// the Dock leave free. A display change builds them again, so the light
    /// never stays at an old resolution.
    private func rebuildWindows() {
        guard settings.beatGlowEnabled else { return }
        for window in windows { window.orderOut(nil) }
        windows = NSScreen.screens.map { screen in
            let panel = makePanel(for: screen)
            panel.orderFrontRegardless()
            return panel
        }
    }

    /// The panels carry their colour in a fixed view, so a new song rebuilds
    /// them at the new tint while the light is on.
    private func applyTint(for track: Track?) {
        let tint = BeatGlowLook.tint(for: track)
        guard tint != self.tint else { return }
        self.tint = tint
        guard settings.beatGlowEnabled else { return }
        rebuildWindows()
    }

    private func makePanel(for screen: NSScreen) -> NSPanel {
        let panel = NSPanel(
            contentRect: screen.visibleFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = Self.level
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .fullScreenAuxiliary,
            .ignoresCycle
        ]
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.title = "Beat Glow"

        let hosting = NSHostingView(
            rootView: BeatGlowView(
                style: settings.beatGlowStyle,
                signal: signal,
                color: tint
            )
        )
        hosting.frame = panel.contentLayoutRect
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting
        return panel
    }
}
