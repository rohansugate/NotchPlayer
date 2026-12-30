import AppKit
import Combine
import SwiftUI

/// The menu bar and Dock edges of the stage's screen. The stage window still
/// fills the display, but the cabinet and words stay inside this frame.
@MainActor
final class StageInsets: ObservableObject {
    @Published var edgeInsets = EdgeInsets()
}

struct LyricsStageView: View {
    @ObservedObject var player: NowPlayingService
    @ObservedObject var lyrics: LyricsService
    @ObservedObject var settings: AppSettings
    @ObservedObject var insets: StageInsets

    var body: some View {
        let showsLyrics = settings.showLyricsOnDesktop
        let look = LyricsLook(
            style: settings.lyricsStyle,
            theme: settings.lyricsTheme,
            backdrop: settings.flowersBackdrop,
            track: player.track,
            accent: settings.lyricAccent,
            cloudsBackdrop: settings.cloudsBackdrop,
            albumBackground: settings.albumBackground,
            albumBlur: settings.albumBlur
        )
        // The stage window fills the display, but Arcade's words must not sit
        // under the menu bar or the Dock; the other styles stay edge to edge.
        // Art alone has no words, so it fills the whole display.
        let edgeInsets = showsLyrics && look.arcade ? insets.edgeInsets : EdgeInsets()
        let paused = !settings.stageVisible || player.track?.isPlaying != true
        return ZStack(alignment: .bottomTrailing) {
            Group {
                if showsLyrics {
                    LyricsCanvas(
                        lines: shownLines(lyrics, player),
                        style: settings.lyricsStyle,
                        theme: look.stageTheme,
                        colors: look.colors,
                        flowers: look.flowers,
                        clouds: look.clouds,
                        terminalLanguage: settings.terminalLanguage,
                        starsFont: settings.starsFont,
                        offset: settings.lyricOffset,
                        position: { player.position(at: $0) },
                        paused: !settings.stageVisible,
                        overAlbumArt: look.albumBackground != nil,
                        // The island page falls back the same way before lyrics load.
                        placeholder: lyrics.status.isEmpty ? "Looking for lyrics…" : lyrics.status,
                        trackTitle: player.track?.title,
                        trackArtist: player.track?.artist
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background { LyricsBackdrop(look: look, paused: paused) }
                } else if settings.albumBackground != nil {
                    // Art alone: the desktop shows only the sleeve, blurred
                    // sleeve or vinyl record, whatever lyric style is picked.
                    LyricsBackdrop(look: look, paused: paused)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Color.clear
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            // The sample track must not read as live playback on the big look.
            if player.isDemo {
                Text("DEMO")
                    .font(AppTypography.interface(9, weight: .bold))
                    .kerning(0.8)
                    // The stage's bottom edge is the palest part of the sky,
                    // so the badge turns navy there rather than white.
                    .foregroundStyle(look.clouds?.rim.opacity(0.9) ?? look.ink.opacity(0.35))
                    .padding(10)
            }
        }
        .padding(edgeInsets)
    }
}

@MainActor
final class LyricsStageController {
    private var panel: NSPanel
    private let player: NowPlayingService
    private let lyrics: LyricsService
    private let settings: AppSettings
    private let insets: StageInsets
    private var cancellables: Set<AnyCancellable> = []
    private var visible = false
    /// One stage per other display while the lyrics are on every desktop: a
    /// window that joins every Space covers every desktop of its own display
    /// only, so each display needs its own panel.
    private var extraPanels: [(screen: NSScreen, panel: NSPanel, insets: StageInsets)] = []
    /// The Space the follow stage was last put on, so the timer that watches
    /// the active display does nothing while nothing changed.
    private var followedSpace: UInt64?

    init(player: NowPlayingService, lyrics: LyricsService, settings: AppSettings) {
        self.player = player
        self.lyrics = lyrics
        self.settings = settings
        let insets = StageInsets()
        self.insets = insets

        panel = Self.makePanel(
            player: player,
            lyrics: lyrics,
            settings: settings,
            desktop: settings.lyricsDesktop,
            insets: insets
        )

        // `@Published` notifies before the new value is readable from the
        // model, so every sink hops once before asking `sync()` what is
        // actually there.
        settings.$showLyricsOnDesktop
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.sync() }
            .store(in: &cancellables)
        // The album art is its own desktop layer: changing it can show or
        // hide the stage even when the lyric switch does not move.
        settings.$albumArtMode
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.sync() }
            .store(in: &cancellables)
        lyrics.$lines
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.sync() }
            .store(in: &cancellables)
        // A track with no lyrics resolves without ever changing `lines`, so the
        // stage also follows the resolved state itself.
        lyrics.$missing
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.sync() }
            .store(in: &cancellables)
        player.$track
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.sync() }
            .store(in: &cancellables)

        settings.$lyricsDesktop
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] desktop in
                guard let self else { return }
                self.applyDesktop(desktop)
            }
            .store(in: &cancellables)

        // Clicking a desktop number while the stage is already pinned moves it.
        settings.$pinnedSpace
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.settings.lyricsDesktop == .desktop else { return }
                self.pinToChosenDesktop(mode: self.settings.lyricsDesktop)
            }
            .store(in: &cancellables)

        // A chosen desktop is applied on launch too, not just when the setting
        // changes: the stage starts out wherever the app was opened.
        applyDesktop(settings.lyricsDesktop)

        // A pin has to hold when the user switches desktops, and a following
        // stage has to be findable after a pin: both are re-homed here.
        _ = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                switch self.settings.lyricsDesktop {
                case .follow: self.followActiveDesktop(mode: self.settings.lyricsDesktop)
                case .desktop: self.pinToChosenDesktop(mode: self.settings.lyricsDesktop)
                case .all: break
                }
            }
        }

        // Moving focus to another display need not change the active Space,
        // and SkyLight does not announce the active display, so Follow also
        // checks on a short timer while the stage is visible.
        Timer.publish(every: 0.5, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self, self.visible, self.settings.lyricsDesktop == .follow else { return }
                self.followActiveDesktop(mode: .follow)
            }
            .store(in: &cancellables)

        // The stage lives as long as the app, so the observation is never removed.
        _ = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.reposition()
                self.pinToChosenDesktop(mode: self.settings.lyricsDesktop)
            }
        }
    }

    /// The stage fills the desktop above its picture and below its icons:
    /// every window and icon the user clicks stays above.
    nonisolated static var level: NSWindow.Level {
        NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
    }

    /// The stage's window behaviour; the selftest checks the desktop choice.
    var collectionBehavior: NSWindow.CollectionBehavior { panel.collectionBehavior }

    /// The stage's window number; the selftest checks where SkyLight put it.
    var windowNumber: Int { panel.windowNumber }

    /// The stage's window visibility; the selftest checks the hide path.
    var isVisible: Bool { panel.isVisible }

    #if DEBUG
    /// Every stage panel, the island display's first; the selftest checks
    /// that "All desktops" covers each screen.
    var panelsForChecks: [NSPanel] { [panel] + extraPanels.map(\.panel) }
    #endif

    private static func makePanel(
        player: NowPlayingService,
        lyrics: LyricsService,
        settings: AppSettings,
        desktop: LyricsDesktop,
        insets: StageInsets
    ) -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = Self.level
        panel.collectionBehavior = desktop.collectionBehavior
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        let hosting = NSHostingView(
            rootView: LyricsStageView(
                player: player,
                lyrics: lyrics,
                settings: settings,
                insets: insets
            )
        )
        // The panel starts at zero and is sized to the display later. Without
        // a real frame the hosting view keeps a zero canvas and the stage is
        // transparent, so give it the panel's content size and let it follow
        // every resize.
        hosting.frame = panel.contentLayoutRect
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting
        return panel
    }

    private func applyDesktop(_ desktop: LyricsDesktop) {
        if panel.collectionBehavior.contains(.canJoinAllSpaces), desktop != .all {
            // A window that has just left "every desktop" ignores a move in the
            // same turn (measured), so the stage is built again as a managed
            // window: a fresh one takes the move at once, even before it shows.
            rebuild(desktop: desktop)
            placeStage(for: desktop)
            return
        }

        if desktop == .all {
            panel.collectionBehavior = desktop.collectionBehavior
            // Every display gets a stage of its own; the island's display
            // keeps the original panel, moved back to its screen.
            reposition()
            // A window that has just left a pinned desktop can ignore
            // canJoinAllSpaces in the same turn (measured across displays),
            // so the join is checked and the stage built again if it did not
            // take. A hidden window reports no Spaces either way, and a
            // rebuild is harmless there.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                guard let self, self.settings.lyricsDesktop == .all,
                      let desktops = Spaces.displays()?.first?.desktops
                else { return }
                let joined = Spaces.spaces(of: self.panel.windowNumber)
                guard !Set(desktops.ids).isSubset(of: Set(joined)) else { return }
                self.rebuild(desktop: .all)
            }
            return
        }

        panel.collectionBehavior = desktop.collectionBehavior
        guard desktop != .all else { return }
        // A window that is on screen when the behaviour changes is ready at
        // once; one that is still hidden can take up to a second.
        if visible { panel.orderFrontRegardless() }
        placeStage(for: desktop)
    }

    /// The screen the stage belongs on: the pinned desktop's display, the one
    /// the lyrics are following to, or the island's own when they are on every
    /// desktop. One owner, so every move and replay fills the right display.
    func stageScreen() -> NSScreen? {
        let space: UInt64?
        switch settings.lyricsDesktop {
        case .desktop: space = settings.pinnedSpace
        case .follow: space = Spaces.currentSpace()
        case .all: space = nil
        }
        if let space, let found = Spaces.desktop(of: space) {
            return found.display.screen
        }
        return ScreenChoice.preferred()
    }

    /// Builds the stage again with another behaviour: a fresh window takes a
    /// behaviour and a move at once, where a re-used one can ignore them.
    private func rebuild(desktop: LyricsDesktop) {
        panel.orderOut(nil)
        panel = Self.makePanel(
            player: player,
            lyrics: lyrics,
            settings: settings,
            desktop: desktop,
            insets: insets
        )
        reposition()
        if visible { showPanel() }
    }

    /// Orders the panel front after the inset change has reached SwiftUI, so
    /// the first frame is already clear of the menu bar and Dock.
    private func showPanel() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.visible else { return }
            // The inset change reaches SwiftUI on this turn; lay the hosting
            // view out before the first frame so it cannot flash under the
            // menu bar or the Dock.
            self.panel.contentView?.needsLayout = true
            self.panel.contentView?.layoutSubtreeIfNeeded()
            self.panel.orderFrontRegardless()
        }
    }

    /// Puts the stage where the choice says it belongs. `@Published` emits in
    /// willSet, so the mode has to be passed in: a sink that read `settings`
    /// here would still see the previous choice and do nothing.
    private func placeStage(for desktop: LyricsDesktop) {
        switch desktop {
        case .all: break
        case .follow: followActiveDesktop(mode: desktop)
        case .desktop: pinToChosenDesktop(mode: desktop)
        }
    }

    /// `.moveToActiveSpace` does not re-home a window that already has a Space,
    /// so following after a pin needs one explicit move to the desktop showing
    /// on the active display, which may be on another screen.
    private func followActiveDesktop(mode: LyricsDesktop) {
        guard mode == .follow, let target = Spaces.currentSpace() else { return }
        let onTarget = Spaces.spaces(of: panel.windowNumber).contains(target)
        if onTarget, followedSpace == target { return }
        followedSpace = target
        if !onTarget { moveWindow(to: target) }
        reposition()
    }

    /// Puts the stage on the desktop the user picked and leaves it there.
    private func pinToChosenDesktop(mode: LyricsDesktop) {
        guard mode == .desktop else { return }

        // A desktop removed in Mission Control cannot keep the lyrics, and a
        // first pick with nothing stored means the one showing now.
        var target = settings.pinnedSpace
        if target == 0 || Spaces.desktop(of: target) == nil {
            guard let current = Spaces.currentSpace() else { return }
            target = current
            settings.pinnedSpace = current
        }

        guard !Spaces.spaces(of: panel.windowNumber).contains(target) else {
            reposition()
            return
        }
        moveWindow(to: target)
        reposition()
    }

    /// A managed window takes a move in a few milliseconds, hidden or shown
    /// (measured), so one ask is enough: the one slow case — a window that has
    /// just left "every desktop" — is built again instead of asking twice.
    private func moveWindow(to target: UInt64) {
        Spaces.move(window: panel.windowNumber, to: target)
    }

    func sync() {
        // A track change empties the lines while the lookup runs, so an empty
        // list on its own is not "nothing to show": the stage stays up with
        // the status line until the lookup finishes. Only a finished lookup
        // with no lyrics hands the desktop back.
        // The sample's lines are the demo's own, so its lookup cannot find
        // them: a demo stage stays up instead of flickering between the seed
        // and the real song's metadata.
        #if DEBUG
        let fixture = ProcessInfo.processInfo.environment["NP_DEMO_FIXTURE"] != nil
        #else
        let fixture = false
        #endif
        let hasTrack = player.track != nil || fixture
        let lyricsWanted = settings.showLyricsOnDesktop
            && hasTrack
            && (!lyrics.lines.isEmpty || !lyrics.missing || player.isDemo || fixture)
        // Art alone keeps the desktop stage up with the lyrics switch off.
        let artWanted = settings.albumBackground != nil && hasTrack
        let shouldShow = lyricsWanted || artWanted

        if shouldShow {
            guard !visible else { return }
            visible = true
            reposition()
            settings.stageVisible = true
            showPanel()
        } else {
            // Order out even when the flag already says hidden: a panel can be
            // on screen from a previous show, and the setting is the owner.
            visible = false
            settings.stageVisible = false
            panel.orderOut(nil)
            syncExtraPanels()
        }
    }

    private func reposition() {
        guard visible, let screen = stageScreen() else { return }
        // The stage fills the entire screen with the line, under the desktop
        // icons and behind every ordinary window, rather than sitting in a
        // card in the middle.
        place(panel, insets: insets, on: screen)
        // A display added or removed changes which screens still need one.
        syncExtraPanels()
    }

    /// Fills `screen` with `window` and sets the menu bar and Dock edges of
    /// its view, so Arcade's words stay clear of them.
    private func place(_ window: NSPanel, insets: StageInsets, on screen: NSScreen) {
        let frame = screen.frame
        let visibleFrame = screen.visibleFrame
        insets.edgeInsets = EdgeInsets(
            top: max(0, frame.maxY - visibleFrame.maxY),
            leading: max(0, visibleFrame.minX - frame.minX),
            bottom: max(0, visibleFrame.minY - frame.minY),
            trailing: max(0, frame.maxX - visibleFrame.maxX)
        )
        window.setFrame(frame, display: true)
    }

    /// Keeps one stage panel on every screen while the lyrics show on every
    /// desktop. A window that joins every Space covers all the desktops of
    /// one display only, so each other display gets its own panel. Leaving
    /// that choice or hiding the lyrics closes the extra panels.
    private func syncExtraPanels() {
        let primary = stageScreen()
        let wanted = (visible && settings.lyricsDesktop == .all)
            ? NSScreen.screens.filter { $0 !== primary }
            : []
        extraPanels.removeAll { extra in
            let stays = wanted.contains { $0 === extra.screen }
            if !stays { extra.panel.close() }
            return !stays
        }
        for screen in wanted {
            if let existing = extraPanels.first(where: { $0.screen === screen }) {
                place(existing.panel, insets: existing.insets, on: screen)
                if !existing.panel.isVisible { existing.panel.orderFrontRegardless() }
                continue
            }
            let extraInsets = StageInsets()
            let extra = Self.makePanel(
                player: player,
                lyrics: lyrics,
                settings: settings,
                desktop: .all,
                insets: extraInsets
            )
            place(extra, insets: extraInsets, on: screen)
            extra.orderFrontRegardless()
            extraPanels.append((screen: screen, panel: extra, insets: extraInsets))
        }
    }
}
