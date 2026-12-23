import AppKit
import Combine

/// The app's entry point: the executable target calls this, so the app's code
/// can live in the library the checks read.
public enum NotchPlayerApp {
    /// Used by `--fontcheck` and the build script: proves the faces resolve
    /// from the built app's own Resources/Fonts, not the source-tree fallback
    /// the checks use.
    public static func fontCheck() -> Bool {
        AppTypography.register()
        print("fonts: \(AppTypography.resolvedDirectory)")
        let display = NSFont(name: AppTypography.letterName, size: 12)?.fontName ?? "missing"
        let regular = NSFont(name: AppTypography.interfaceName, size: 12)?.fontName ?? "missing"
        let medium = NSFont(name: AppTypography.interfaceMediumName, size: 12)?.fontName ?? "missing"
        let neon = NSFont(name: AppTypography.neonName, size: 12)?.fontName ?? "missing"
        let cloud = NSFont(name: AppTypography.cloudName, size: 12)?.fontName ?? "missing"
        let arcade = NSFont(name: AppTypography.arcadeName, size: 12)?.fontName ?? "missing"
        print("playfair \(display); interface \(regular); medium \(medium); neon \(neon); cloud \(cloud); arcade \(arcade)")
        return AppTypography.isAvailable
    }

    public static func run() {
        // Type Garden's fonts have to be registered before the first view
        // resolves the garden's words or the interface's labels.
        AppTypography.register()
        // Top-level code already runs on the main thread; asserting it lets
        // AppKit's main-actor types be constructed before the run loop.
        MainActor.assumeIsolated {
            let app = NSApplication.shared
            let delegate = AppDelegate()
            app.delegate = delegate
            app.setActivationPolicy(.accessory)
            app.run()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = AppSettings.shared
    private let player = NowPlayingService()
    private var syncReadout: SyncReadout?
    private let lyrics = LyricsService()
    private lazy var api = APIClient(settings: settings)
    private lazy var soundEqualizer = SoundEqualizer(settings: settings, player: player)
    private lazy var beatGlow = BeatGlowController(settings: settings, player: player)
    private lazy var headphones = HeadphonesMonitor()
    private lazy var wallpaper = WallpaperController(settings: settings, player: player)

    private var island: IslandController?
    private var dashboardWindow: DashboardWindowController?
    private var stage: LyricsStageController?
    private var keyShortcuts: KeyShortcutController?
    private var statusItem: NSStatusItem?
    private var cancellables: Set<AnyCancellable> = []
    private var loadedTrackID = ""

    func applicationDidFinishLaunching(_ notification: Notification) {
        let demo = ProcessInfo.processInfo.arguments.contains("--demo")
        let sync = ProcessInfo.processInfo.arguments.contains("--sync")
        let show = ProcessInfo.processInfo.arguments.contains("--show")
        #if DEBUG
        let dashboard = ProcessInfo.processInfo.arguments.contains("--dashboard")
        let islandLyrics = ProcessInfo.processInfo.arguments.contains("--island")
        #endif

        island = IslandController(
            player: player,
            settings: settings,
            lyrics: lyrics,
            headphones: headphones
        )
        keyShortcuts = KeyShortcutController(settings: settings) { [weak self] action in
            self?.performShortcut(action)
        }
        dashboardWindow = DashboardWindowController(
            player: player,
            lyrics: lyrics,
            settings: settings,
            api: api,
            sound: soundEqualizer,
            beatGlow: beatGlow,
            shortcuts: keyShortcuts,
            headphones: headphones,
            wallpaper: wallpaper
        )
        keyShortcuts?.start()
        stage = LyricsStageController(player: player, lyrics: lyrics, settings: settings)
        // The edge light follows its stored switch from launch, with or
        // without the Dashboard, so it is part of the desktop like the lyrics.
        beatGlow.start()
        // The wallpaper is part of the desktop too: a stored picture shows
        // from launch, behind the lyrics and icons.
        wallpaper.start()

        island?.show()
        // The headphone watcher starts quietly: a pair already connected at
        // launch does not show a moment until it connects again.
        headphones.start()
        // A relaunch with `--show` comes back to the open player rather than
        // the collapsed notch. Debug builds can also open the Dashboard and
        // the island's lyric page for a local UI check.
        if show { island?.open(.nowPlaying) }
        #if DEBUG
        if islandLyrics { island?.open(.lyrics) }
        if dashboard { dashboardWindow?.show() }
        #endif
        installStatusItem()

        player.$track
            .sink { [weak self] track in
                guard let self else { return }
                if let track {
                    // Clear synchronously so the new title never sits above the
                    // previous song's line for a frame.
                    if track.id != self.loadedTrackID {
                        self.loadedTrackID = track.id
                        self.lyrics.clear()
                    }
                    Task { await self.lyrics.load(for: track, folder: self.settings.lyricsFolder) }
                } else {
                    self.loadedTrackID = ""
                    self.lyrics.clear()
                }
            }
            .store(in: &cancellables)

        settings.$lyricsFolder
            .dropFirst()
            .sink { [weak self] _ in
                guard let self, let track = self.player.track else { return }
                Task { await self.lyrics.reload(for: track, folder: self.settings.lyricsFolder) }
            }
            .store(in: &cancellables)

        if demo {
            // The sample opens on its first synced line, however long the
            // lyrics took to arrive.
            lyrics.$lines
                .sink { [weak self] lines in
                    guard let first = lines.first else { return }
                    self?.player.alignDemo(to: first.start)
                }
                .store(in: &cancellables)
        }

        player.start()
        // If the equalizer was left on, bring it back up with the app. The
        // setting is opt-in, so a fresh install never asks for audio capture.
        soundEqualizer.activate()

        if sync {
            syncReadout = SyncReadout(player: player, lyrics: lyrics, settings: settings)
            syncReadout?.start()
        }

        if demo {
            // The sample is up on the first frame, so the look is there at
            // once; a real player still replaces it the moment it answers.
            player.seedSample()

            // Give the players a moment, then give the sample its real
            // metadata and open its lyric page.
            Task {
                try? await Task.sleep(nanoseconds: 3_500_000_000)
                // The page opens before the network fetch: an unreachable
                // lyrics service must not leave the demo on a collapsed
                // island, and the page follows whichever player is up.
                island?.open(.lyrics)
                await player.beginDemo()
                // A real player answered: its page stays, and the sample's
                // countdown is not run for it.
                guard player.isDemo else { return }

                // The sample's desktop stage goes when the sample runs out,
                // rather than leaving its lyrics up over the desktop.
                while player.isDemo {
                    let duration = player.track?.duration ?? 0
                    if duration > 0, player.position() >= duration { break }
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                }
                player.endDemo()
            }
        }

        Task {
            await api.smokeCheck()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        keyShortcuts?.stop()
        headphones.stop()
        soundEqualizer.shutdown()
        player.stop()
    }

    /// Runs the action one global shortcut names. The island and Dashboard
    /// are looked up when the keys are pressed, so a shortcut chosen before
    /// either window exists still works.
    private func performShortcut(_ action: KeyAction) {
        switch action {
        case .playPause:
            player.togglePlayPause()
        case .nextTrack:
            player.next()
        case .previousTrack:
            player.previous()
        case .earlierLyrics:
            settings.lyricOffset -= LyricTiming.offsetStep
        case .laterLyrics:
            settings.lyricOffset += LyricTiming.offsetStep
        case .toggleDesktopLyrics:
            settings.showLyricsOnDesktop.toggle()
        case .toggleNotch:
            if island?.isOpen == true {
                island?.close()
            } else {
                island?.open(.nowPlaying)
            }
        case .showDashboard:
            dashboardWindow?.show()
        }
    }

    // MARK: - Status item

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        // The notch icon names the app, sized small so the item fits the
        // leftmost free menu-bar slot beside the notch, and the autosave name
        // keeps that place across relaunches.
        item.autosaveName = "np.statusItem"
        item.length = NSStatusItem.squareLength
        if let symbol = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "Notch Player") {
            let small = NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
                symbol.draw(in: rect)
                return true
            }
            small.isTemplate = true
            item.button?.image = small
        }
        item.button?.toolTip = "Notch Player"

        item.menu = makeMenu()
        statusItem = item
    }

    /// The item's menu: one state-aware island entry, then the dashboard, the
    /// desktop lyrics, the lyric offset, the demo and Quit.
    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        let toggleItem = NSMenuItem(title: "Show Notch", action: #selector(toggleIsland), keyEquivalent: "")
        toggleItem.target = self
        toggleItem.tag = 103
        menu.addItem(toggleItem)
        menu.addItem(.separator())
        let dashboardItem = NSMenuItem(title: "Dashboard…", action: #selector(openDashboard), keyEquivalent: ",")
        dashboardItem.target = self
        menu.addItem(dashboardItem)

        let lyricsItem = NSMenuItem(title: "Lyrics on the Desktop", action: #selector(toggleLyrics), keyEquivalent: "l")
        lyricsItem.target = self
        lyricsItem.tag = 101
        menu.addItem(lyricsItem)

        // The lyric clock's offset: one tenth of a second either way, so a
        // stream that runs late is lined up without leaving the menu.
        let offsetItem = NSMenuItem(title: "Lyric Offset: ±0.0 s", action: nil, keyEquivalent: "")
        offsetItem.tag = 106
        offsetItem.isEnabled = false
        menu.addItem(offsetItem)

        let earlierItem = NSMenuItem(title: "Earlier Lyrics", action: #selector(nudgeLyrics(_:)), keyEquivalent: "[")
        earlierItem.target = self
        earlierItem.tag = 104
        menu.addItem(earlierItem)

        let laterItem = NSMenuItem(title: "Later Lyrics", action: #selector(nudgeLyrics(_:)), keyEquivalent: "]")
        laterItem.target = self
        laterItem.tag = 105
        menu.addItem(laterItem)

        let demoItem = NSMenuItem(title: "Stop demo", action: #selector(stopDemo), keyEquivalent: "")
        demoItem.target = self
        demoItem.tag = 102
        menu.addItem(demoItem)

        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Quit Notch Player", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        menu.delegate = self
        return menu
    }

    /// A single state-aware entry: opening the card from the menu is how the
    /// island can be found without hunting for the notch's hover.
    @objc private func toggleIsland() {
        if island?.isOpen == true {
            island?.close()
        } else {
            island?.open(.nowPlaying)
        }
    }

    /// Names the toggle entry for what it will do when the menu opens, and
    /// keeps the demo entry out of the way unless a demo is running.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.item(withTag: 103)?.title = island?.isOpen == true ? "Hide Notch" : "Show Notch"
        menu.item(withTag: 102)?.isHidden = !player.isDemo
        menu.item(withTag: 101)?.state = settings.showLyricsOnDesktop ? .on : .off
        let offset = settings.lyricOffset
        menu.item(withTag: 106)?.title = offset == 0
            ? "Lyric Offset: ±0.0 s"
            : String(format: "Lyric Offset: %+.1f s", offset)
        // At either end the nudge has nowhere to go, so the entry says so
        // rather than looking live and doing nothing.
        menu.item(withTag: 104)?.isEnabled = offset > LyricTiming.offsetRange.lowerBound
        menu.item(withTag: 105)?.isEnabled = offset < LyricTiming.offsetRange.upperBound
    }

    @objc private func stopDemo() {
        player.endDemo()
    }

    @objc private func openDashboard() {
        dashboardWindow?.show()
    }

    @objc private func toggleLyrics() {
        settings.showLyricsOnDesktop.toggle()
        statusItem?.menu?.item(withTag: 101)?.state = settings.showLyricsOnDesktop ? .on : .off
    }

    /// Both entries share one action: the item's tag carries the way, so the
    /// pair is not two near copies of the same nudge.
    @objc private func nudgeLyrics(_ sender: NSMenuItem) {
        let direction = sender.tag == 104 ? -1.0 : 1.0
        settings.lyricOffset += direction * LyricTiming.offsetStep
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

}
