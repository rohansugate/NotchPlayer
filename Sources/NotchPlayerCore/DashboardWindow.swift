import AppKit
import Combine
import SwiftUI

enum Pane: String, CaseIterable, Identifiable {
    case nowPlaying, island, lockScreen, desktop, lyrics, sound, beatGlow, keys, headphones, wallpapers, setup, general

    var id: String { rawValue }

    var title: String {
        switch self {
        case .nowPlaying: return "Now Playing"
        case .island: return "Island"
        case .lockScreen: return "Lock Screen"
        case .desktop: return "Desktop"
        case .lyrics: return "Lyrics"
        case .sound: return "Sound"
        case .beatGlow: return "Beat Glow"
        case .keys: return "Keys"
        case .headphones: return "Headphones"
        case .wallpapers: return "Wallpapers"
        case .setup: return "Setup"
        case .general: return "General"
        }
    }

    var symbol: String {
        switch self {
        case .nowPlaying: return "play.circle"
        case .island: return "rectangle.topthird.inset.filled"
        case .lockScreen: return "lock"
        case .desktop: return "display"
        case .lyrics: return "text.quote"
        case .sound: return "slider.horizontal.3"
        case .beatGlow: return "waveform"
        case .keys: return "keyboard"
        case .headphones: return "headphones"
        case .wallpapers: return "photo.on.rectangle.angled"
        case .setup: return "checkmark.shield"
        case .general: return "gearshape"
        }
    }
}

@MainActor
final class DashboardWindowController: NSWindowController, NSWindowDelegate {
    private let settings: AppSettings
    private let player: NowPlayingService
    private let sound: SoundEqualizer
    private let beatGlow: BeatGlowController
    private let shortcuts: KeyShortcutController
    private let headphones: HeadphonesMonitor
    private let wallpaper: WallpaperController
    private var cancellables: Set<AnyCancellable> = []

    init(
        player: NowPlayingService,
        lyrics: LyricsService,
        settings: AppSettings,
        api: APIClient,
        sound: SoundEqualizer? = nil,
        beatGlow: BeatGlowController? = nil,
        shortcuts: KeyShortcutController? = nil,
        headphones: HeadphonesMonitor? = nil,
        wallpaper: WallpaperController? = nil
    ) {
        let sound = sound ?? SoundEqualizer(settings: settings, player: player)
        let beatGlow = beatGlow ?? BeatGlowController(
            settings: settings,
            player: player
        )
        let shortcuts = shortcuts ?? KeyShortcutController(settings: settings) { _ in }
        let headphones = headphones ?? HeadphonesMonitor()
        let wallpaper = wallpaper ?? WallpaperController(settings: settings, player: player)
        self.settings = settings
        self.player = player
        self.sound = sound
        self.beatGlow = beatGlow
        self.shortcuts = shortcuts
        self.headphones = headphones
        self.wallpaper = wallpaper
        // Tall enough for the General page's Color and Settings rows plus the
        // Quit row. The hosting view settles near this height; asking for much
        // more only adds empty space below the page.
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 940, height: 760),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Dashboard"
        window.titlebarAppearsTransparent = true
        window.minSize = NSSize(width: 760, height: 520)
        // Never let saved window state put the Dashboard window off screen.
        window.isRestorable = false
        // Opening the Dashboard while on another desktop must not pull the
        // user back to the desktop the window was first opened on: the Desktop
        // page is about the desktop they are on now.
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.center()
        window.contentView = NSHostingView(
            rootView: DashboardRootView(
                player: player,
                lyrics: lyrics,
                settings: settings,
                api: api,
                sound: sound,
                beatGlow: beatGlow,
                shortcuts: shortcuts,
                headphones: headphones,
                wallpaper: wallpaper
            )
        )
        super.init(window: window)
        window.delegate = self

        // The title bar is transparent, so the window's own background and
        // appearance have to follow the chosen Dashboard colour. The cover
        // can change with the track, so both publishers feed the same paint.
        // `@Published` emits before the property is stored, so the paint uses
        // the value the publisher hands over rather than rereading the owner.
        settings.$dashboardColor
            .sink { [weak self] color in
                guard let self else { return }
                self.applyDashboardAppearance(choice: color, track: self.player.track)
            }
            .store(in: &cancellables)
        player.$track
            // The player republishes its track every poll. Only the identity
            // and the artwork can change this window's colour.
            .removeDuplicates { old, new in
                old?.id == new?.id && old?.artwork === new?.artwork
            }
            .sink { [weak self] track in
                guard let self else { return }
                self.applyDashboardAppearance(choice: self.settings.dashboardColor, track: track)
            }
            .store(in: &cancellables)
        applyDashboardAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        guard let window else { return }
        applyDashboardAppearance()
        clampToScreen(window)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        settings.dashboardVisible = true

        // A restored frame can be applied just after ordering the window front.
        for delay in [0.15, 1.2] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, let window = self.window else { return }
                self.clampToScreen(window)
            }
        }
    }

    /// Paints the window around the SwiftUI content. Gray leaves AppKit's own
    /// window appearance alone; the fixed and album choices force the matching
    /// light or dark appearance so the title bar and controls stay legible.
    private func applyDashboardAppearance() {
        applyDashboardAppearance(choice: settings.dashboardColor, track: player.track)
    }

    private func applyDashboardAppearance(choice: DashboardColor, track: Track?) {
        guard let window else { return }
        let systemAppearance = NSApplication.shared.effectiveAppearance
        let systemScheme: ColorScheme = systemAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? .dark
            : .light
        let look = DashboardAppearance.resolve(
            choice: choice,
            track: track,
            systemScheme: systemScheme
        )
        window.appearance = look.appearanceName.flatMap { NSAppearance(named: $0) }
        window.backgroundColor = look.windowBackground
    }

    /// Keeps the whole title bar on a visible display, even if the frame was
    /// restored somewhere the current screen layout no longer covers.
    private func clampToScreen(_ window: NSWindow) {
        let visible = (window.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
        guard let visible else { return }
        var frame = window.frame
        frame.size.width = min(frame.width, visible.width)
        frame.size.height = min(frame.height, visible.height)
        frame.origin.x = min(max(frame.minX, visible.minX), visible.maxX - frame.width)
        frame.origin.y = min(max(frame.minY, visible.minY), visible.maxY - frame.height)
        if frame != window.frame {
            window.setFrame(frame, display: true)
        }
    }

    func windowWillClose(_ notification: Notification) {
        settings.dashboardVisible = false
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard let window else { return }
        let visible = window.occlusionState.contains(.visible)
        if settings.dashboardVisible != visible {
            settings.dashboardVisible = visible
        }
    }
}

struct DashboardRootView: View {
    @ObservedObject var player: NowPlayingService
    @ObservedObject var lyrics: LyricsService
    @ObservedObject var settings: AppSettings
    @ObservedObject var api: APIClient
    @ObservedObject var sound: SoundEqualizer
    @ObservedObject var beatGlow: BeatGlowController
    @ObservedObject var shortcuts: KeyShortcutController
    @ObservedObject var headphones: HeadphonesMonitor
    let wallpaper: WallpaperController

    #if DEBUG
    @State private var selection: Pane = Pane(
        rawValue: ProcessInfo.processInfo.environment["NP_DASHBOARD_PANE"] ?? ""
    ) ?? .island
    #else
    @State private var selection: Pane = .island
    #endif
    @Environment(\.colorScheme) private var systemScheme

    private var look: DashboardAppearance {
        DashboardAppearance.resolve(
            choice: settings.dashboardColor,
            track: player.track,
            systemScheme: systemScheme
        )
    }

    var body: some View {
        NavigationSplitView {
            // The sidebar's own material sits above a List background, so a
            // custom colour needs a layer inside the column rather than only a
            // background behind the List.
            ZStack {
                if look.isCustom {
                    look.sidebar
                }
                List(selection: $selection) {
                    Section {
                        row(.nowPlaying)
                    } header: {
                        Text("Now Playing")
                            .font(AppTypography.interface(10, weight: .medium))
                    }
                    Section {
                        row(.island)
                        row(.lockScreen)
                        row(.desktop)
                        row(.lyrics)
                        row(.sound)
                        row(.beatGlow)
                        row(.headphones)
                    } header: {
                        Text("Features")
                            .font(AppTypography.interface(10, weight: .medium))
                    }
                    Section {
                        row(.wallpapers)
                        row(.setup)
                        row(.keys)
                        row(.general)
                    } header: {
                        Text("Settings")
                            .font(AppTypography.interface(10, weight: .medium))
                    }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(look.isCustom ? .hidden : .automatic)
            }
            .navigationSplitViewColumnWidth(min: 196, ideal: 210, max: 240)
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    detail
                }
                .padding(28)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .background(look.background)
        }
        .frame(minWidth: 760, minHeight: 520)
        .background(look.background)
        .environment(\.colorScheme, look.scheme)
        // Type Garden's interface face, inherited by buttons, pickers and the
        // sidebar; every explicit label above overrides it where it needs a
        // different size.
        .font(AppTypography.interface(12))
        .buttonStyle(InterfaceButtonStyle())
    }

    private func row(_ pane: Pane) -> some View {
        // The sidebar's words are part of the interface too; the SF Symbol
        // keeps its own font so it stays a symbol rather than a monospaced
        // fallback glyph.
        HStack(spacing: 7) {
            Image(systemName: pane.symbol)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 16)
            Text(pane.title)
                .font(AppTypography.interface(12))
        }
        .tag(pane)
    }

    @ViewBuilder
    private var detail: some View {
        switch selection {
        case .nowPlaying:
            NowPlayingPane(player: player, lyrics: lyrics)
        case .island:
            IslandPane(settings: settings)
        case .desktop:
            DesktopPane(settings: settings, player: player)
        case .lyrics:
            LyricsPane(
                player: player, lyrics: lyrics, settings: settings,
                cardForeground: look.cardForeground
            )
        case .sound:
            SoundPane(settings: settings, sound: sound)
        case .beatGlow:
            BeatGlowPane(settings: settings, beatGlow: beatGlow)
        case .keys:
            KeysPane(settings: settings, shortcuts: shortcuts)
        case .headphones:
            HeadphonesPane(settings: settings, headphones: headphones)
        case .wallpapers:
            WallpapersPane(settings: settings, wallpaper: wallpaper)
        case .setup:
            SetupPane(
                player: player,
                settings: settings,
                sound: sound,
                beatGlow: beatGlow
            )
        case .general:
            GeneralPane(player: player, lyrics: lyrics, settings: settings, api: api)
        default:
            ComingSoonPane(pane: selection)
        }
    }
}

// MARK: - Panes

/// A native NSSegmentedControl, so the arrow keys, focus ring and the
/// accessibility tree stay macOS's, with DM Mono labels. AppKit ignores a
/// SwiftUI font on its segmented control, so the face is set on the control
/// itself; equal segment widths keep the control filling its row.
struct InterfaceSegmentedPicker<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String

    var body: some View {
        GeometryReader { geometry in
            NativeSegmentedControl(
                options: options,
                selection: $selection,
                title: title,
                segmentWidth: geometry.size.width / CGFloat(max(options.count, 1))
            )
        }
        .frame(height: 24)
    }
}

private struct NativeSegmentedControl<Option: Hashable>: NSViewRepresentable {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    let segmentWidth: CGFloat

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(
            labels: options.map(title),
            trackingMode: .selectOne,
            target: context.coordinator,
            action: #selector(Coordinator.changed(_:))
        )
        control.segmentStyle = .rounded
        control.font = NSFont(name: AppTypography.interfaceName, size: 11)
        control.setContentHuggingPriority(.defaultLow, for: .horizontal)
        control.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        if let index = options.firstIndex(of: selection) {
            control.selectedSegment = index
        }
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.parent = self
        control.segmentCount = options.count
        for (index, option) in options.enumerated() {
            control.setLabel(title(option), forSegment: index)
            control.setWidth(segmentWidth, forSegment: index)
        }
        control.font = NSFont(name: AppTypography.interfaceName, size: 11)
        if let index = options.firstIndex(of: selection) {
            control.selectedSegment = index
        }
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView: NSSegmentedControl,
        context: Context
    ) -> CGSize? {
        CGSize(
            width: proposal.width ?? nsView.intrinsicContentSize.width,
            height: 24
        )
    }

    final class Coordinator: NSObject {
        var parent: NativeSegmentedControl

        init(_ parent: NativeSegmentedControl) {
            self.parent = parent
        }

        @objc func changed(_ sender: NSSegmentedControl) {
            let index = sender.selectedSegment
            guard parent.options.indices.contains(index) else { return }
            parent.selection = parent.options[index]
        }
    }
}

/// A quiet rounded button in DM Mono. AppKit's default push button keeps the
/// system face, so the Dashboard window's text buttons use this style instead;
/// cards, swatches and transport icons keep their own plain styles.
struct InterfaceButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTypography.interface(12))
            .foregroundStyle(isEnabled ? Color.primary : Color.secondary.opacity(0.55))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.14 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        isFocused ? Color.accentColor : Color.primary.opacity(0.16),
                        lineWidth: isFocused ? 2 : 1
                    )
            )
    }
}

/// The exception to the button style: a link stays a link, but in DM Mono.
struct InterfaceLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTypography.interface(12))
            .foregroundStyle(Color.accentColor.opacity(configuration.isPressed ? 0.7 : 1))
    }
}

/// The GroupBox headings all use the interface face at the same weight and
/// secondary tone, so a section never looks like a different kind of label.
struct DashboardSectionLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(AppTypography.interface(11, weight: .medium))
            .foregroundStyle(.secondary)
    }
}

struct PaneTitle: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AppTypography.interface(22, weight: .semibold))
            if let subtitle {
                Text(subtitle)
                    .font(AppTypography.interface(12))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct NowPlayingPane: View {
    @ObservedObject var player: NowPlayingService
    @ObservedObject var lyrics: LyricsService

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PaneTitle(title: "Now Playing", subtitle: "Apple Music, Spotify and Amazon Music, picked up by themselves")

            HStack(spacing: 14) {
                if let artwork = player.track?.artwork {
                    Image(nsImage: artwork)
                        .resizable()
                        .frame(width: 68, height: 68)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(.quaternary)
                        .frame(width: 68, height: 68)
                        .overlay(Image(systemName: "music.note").foregroundStyle(.secondary))
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(player.track?.title ?? "Nothing playing")
                        .font(AppTypography.interface(15, weight: .semibold))
                    Text(player.track?.artist ?? "Start a song in Music, Spotify or Amazon Music")
                        .font(AppTypography.interface(12))
                        .foregroundStyle(.secondary)
                    if let track = player.track {
                        Text("\(track.source.name) · \(track.isPlaying ? "playing" : "paused")")
                            .font(AppTypography.interface(11))
                            .foregroundStyle(.tertiary)
                    }
                }

                Spacer()

                TransportRow(player: player, tint: .primary, spacing: 14)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.quaternary.opacity(0.5)))

            GroupBox {
                HStack {
                    Text(lyrics.lines.isEmpty ? (lyrics.status.isEmpty ? "Nothing loaded yet" : lyrics.status) : "\(lyrics.lines.count) timed lines")
                        .font(AppTypography.interface(12))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(6)
            } label: {
                DashboardSectionLabel(title: "Lyrics")
            }

            Text("Needs Automation permission for Music or Spotify the first time. Amazon Music needs no permission. Timing is read once a second and interpolated in between.")
                .font(AppTypography.interface(11))
                .foregroundStyle(.tertiary)

            if player.hint != nil {
                Button("Open Automation Settings…") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(InterfaceLinkButtonStyle())
            }
        }
    }
}

struct IslandPane: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PaneTitle(title: "Island", subtitle: "The notch, or an oval under the top edge")

            VStack(alignment: .leading, spacing: 8) {
                Text("Shape").font(AppTypography.interface(12, weight: .medium)).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    ForEach(IslandShape.allCases) { shape in
                        Button {
                            settings.islandShape = shape
                        } label: {
                            SelectableCard(selected: settings.islandShape == shape) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(shape.title).font(AppTypography.interface(13, weight: .semibold))
                                    Text(shape.subtitle)
                                        .font(AppTypography.interface(11))
                                        .foregroundStyle(.secondary)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                // One subtitle wraps and the other does not:
                                // keep both cards the same height.
                                .frame(minHeight: 48, alignment: .topLeading)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Cover").font(AppTypography.interface(12, weight: .medium)).foregroundStyle(.secondary)
                InterfaceSegmentedPicker(
                    options: CoverSize.allCases,
                    selection: $settings.coverSize,
                    title: { $0.title }
                )
            }

            Text("Hover the island to peek at the song, click it to open the player, or choose Show Notch from the Notch Player menu in the menu bar. Classic attaches to the notch; on a Mac without one it becomes a bar at the top edge. Floating hangs just under the menu bar.")
                .font(AppTypography.interface(11))
                .foregroundStyle(.tertiary)
        }
    }
}

struct LyricsPane: View {
    @ObservedObject var player: NowPlayingService
    @ObservedObject var lyrics: LyricsService
    @ObservedObject var settings: AppSettings
    /// The style cards sit on the Dashboard's own surface, not the lyric
    /// preview's, so their labels follow the Dashboard colour rather than the
    /// button's inherited foreground.
    let cardForeground: Color
    private let styleCardFillOpacity = 0.22

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PaneTitle(title: "Lyrics", subtitle: "Every word, as it is sung")

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(LyricsStyle.allCases) { style in
                    let selected = settings.lyricsStyle == style
                    Button {
                        settings.lyricsStyle = style
                    } label: {
                        SelectableCard(
                            selected: selected,
                            alignment: .center,
                            selectedFillOpacity: styleCardFillOpacity
                        ) {
                            VStack(spacing: 7) {
                                Image(systemName: style.symbol)
                                    .font(.system(size: 18))
                                Text(style.title)
                                    .font(AppTypography.interface(11, weight: .medium))
                            }
                            .foregroundStyle(cardForeground)
                        }
                        // Debug builds report the card's frame so the
                        // packaged check can click the real picker; release
                        // builds carry no probe.
                        .modifier(CheckFrameProbe(name: "style-\(style.rawValue)"))
                    }
                    .buttonStyle(.plain)
                    // VoiceOver reads the title and selected state on the same
                    // card the frame probe above lets the UI check press.
                    .accessibilityLabel(style.title)
                    .accessibilityValue(selected ? "Selected" : "")
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                LyricsPreview(player: player, lyrics: lyrics, settings: settings)
                    .frame(height: 190)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(.separator, lineWidth: 1)
                    )
                    // The check reads the preview's own frame back and samples
                    // the pixels inside it, so it measures the preview and not
                    // the pane around it.
                    .modifier(CheckFrameProbe(name: "lyrics-preview"))

                // The preview above is the style, so it says which one and
                // what it does, rather than leaving it unnamed.
                VStack(alignment: .leading, spacing: 2) {
                    Text(settings.lyricsStyle.title)
                        .font(AppTypography.interface(15, weight: .semibold))
                    Text(settings.lyricsStyle.subtitle)
                        .font(AppTypography.interface(11))
                        .foregroundStyle(.secondary)
                }
            }

            // The Terminal language is that style's own choice, so it sits
            // where the word colour sits for the styles that use one: under
            // the preview, before the background row.
            if settings.lyricsStyle == .terminal {
                TerminalLanguagePicker(selection: $settings.terminalLanguage)
            }

            // The background row sits under the preview, before the word
            // colour: it is what the style is drawn on, and at the window's
            // default height it has to be reachable without scrolling.
            backgroundRow

            if settings.lyricsStyle.usesWordColor {
                LyricAccentPicker(
                    selection: $settings.lyricAccent,
                    theme: settings.lyricsTheme,
                    album: previewAccent,
                    style: settings.lyricsStyle,
                    sky: settings.lyricsStyle.usesSky && settings.cloudsBackdrop == .sky
                        ? CloudsSky.day
                        : nil,
                    arcade: settings.lyricsStyle == .arcade
                )
            }

            // Stars has its own face choice; other styles keep the face they
            // were designed with.
            if settings.lyricsStyle == .stars {
                StarsFontPicker(selection: $settings.starsFont)
            }

            Text(settings.showLyricsOnDesktop
                 ? "Fills the whole screen with the current line, under your desktop icons and behind every window, while a song with synced lyrics plays. The stage ignores clicks."
                 : "Turn on “Lyrics on the desktop” to fill the screen with the current line behind your windows and icons. The island's second page follows the current track either way.")
                .font(AppTypography.interface(11))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Flowers has ten garden papers and a cover match instead of the lyric
    /// theme, so its background row is the swatch pill. Other styles keep the
    /// Black/White control. The toggle drops under the pill when the window is
    /// too narrow for both.
    @ViewBuilder
    private var backgroundRow: some View {
        if settings.lyricsStyle == .flowers {
            HStack(alignment: .top, spacing: 16) {
                backgroundLabel
                    .padding(.top, 5)

                VStack(alignment: .leading, spacing: 6) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 16) {
                            flowersPicker
                            Spacer(minLength: 8)
                            desktopToggle
                        }
                        VStack(alignment: .leading, spacing: 10) {
                            flowersPicker
                            desktopToggle
                        }
                    }

                    // The caption names what the pill picked, so it sits under
                    // the pill rather than under the label.
                    Text(settings.flowersBackdrop.caption(cover: previewCover))
                        .font(AppTypography.interface(10))
                        .foregroundStyle(.tertiary)
                }
            }
        } else if settings.lyricsStyle == .arcade {
            // Arcade is a self-contained cabinet. There is no stage to choose:
            // its screen is the background, so the row names it and keeps the
            // desktop toggle in the same place as the Clouds row.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    backgroundLabel
                    arcadeScreenTag
                    Spacer(minLength: 8)
                    desktopToggle
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 16) {
                        backgroundLabel
                        arcadeScreenTag
                    }
                    desktopToggle
                }
            }
            .modifier(CheckFrameProbe(name: "arcade-background-row"))
        } else if settings.lyricsStyle == .terminal {
            // Terminal is a screen of its own, like Arcade: there is no black
            // or white paper to pick, so the row names the screen and keeps
            // the desktop toggle in its usual place.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    backgroundLabel
                    terminalScreenTag
                    Spacer(minLength: 8)
                    desktopToggle
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 16) {
                        backgroundLabel
                        terminalScreenTag
                    }
                    desktopToggle
                }
            }
            .modifier(CheckFrameProbe(name: "terminal-background-row"))
        } else if settings.lyricsStyle == .newspaper {
            // Newspaper Match Cut prints its own newsprint page, so the row
            // names that paper instead of offering a theme it would ignore.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    backgroundLabel
                    newspaperPageTag
                    Spacer(minLength: 8)
                    desktopToggle
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 16) {
                        backgroundLabel
                        newspaperPageTag
                    }
                    desktopToggle
                }
            }
            .modifier(CheckFrameProbe(name: "newspaper-background-row"))
        } else if settings.lyricsStyle == .native {
            // Native Apps draws its own dark board with chat bubbles, so the
            // row names that board instead of offering a theme it ignores.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    backgroundLabel
                    nativeBoardTag
                    Spacer(minLength: 8)
                    desktopToggle
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 16) {
                        backgroundLabel
                        nativeBoardTag
                    }
                    desktopToggle
                }
            }
            .modifier(CheckFrameProbe(name: "native-background-row"))
        } else if settings.lyricsStyle.usesSky {
            // Clouds adds its own sky to the usual black and white stages.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    backgroundLabel
                    CloudsStagePicker(selection: stageSelection)
                    Spacer(minLength: 8)
                    desktopToggle
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 16) {
                        backgroundLabel
                        CloudsStagePicker(selection: stageSelection)
                    }
                    desktopToggle
                }
            }
            // The whole row, not just its pills: the packaged check reads
            // this to prove the label and the desktop toggle are on the page
            // at the window's default height too.
            .modifier(CheckFrameProbe(name: "clouds-background-row"))
        } else {
            HStack(spacing: 16) {
                backgroundLabel
                InterfaceSegmentedPicker(
                    options: LyricsTheme.allCases,
                    selection: $settings.lyricsTheme,
                    title: { $0.title }
                )
                .frame(width: 220)

                desktopToggle
            }
        }
    }

    /// The Clouds stage picker writes through the settings' own mapping: the
    /// black and white stages share the lyric theme, the sky does not.
    private var stageSelection: Binding<CloudsStage> {
        Binding(
            get: { settings.cloudsStage },
            set: { settings.cloudsStage = $0 }
        )
    }

    private var backgroundLabel: some View {
        Text("Background")
            .font(AppTypography.interface(13))
    }

    /// The fixed Arcade background. It reads as a value, not a pill: the
    /// cabinet is part of the style, not another stage to choose.
    private var arcadeScreenTag: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            ArcadePalette.base,
                            ArcadePalette.magenta.opacity(0.78),
                            ArcadePalette.cyan.opacity(0.62)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 14, height: 14)
                .overlay(
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.75)
                )
            Text("Arcade screen")
                .font(AppTypography.interface(11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Arcade screen background")
        .accessibilityValue("Fixed")
        .modifier(CheckFrameProbe(name: "arcade-background-screen"))
    }

    /// The fixed Terminal background: a dark screen, named rather than
    /// offered as a choice.
    private var terminalScreenTag: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(TerminalPalette.background)
                .frame(width: 14, height: 14)
                .overlay(
                    Text(">_")
                        .font(AppTypography.interface(5, weight: .bold))
                        .foregroundStyle(TerminalPalette.prompt)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.75)
                )
            Text("Dark screen")
                .font(AppTypography.interface(11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Dark screen background")
        .accessibilityValue("Fixed")
    }

    /// The fixed Newspaper Match Cut page: a newsprint swatch and its name,
    /// like the Arcade and Terminal tags.
    private var newspaperPageTag: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(NewspaperPalette.paper)
                .frame(width: 14, height: 14)
                .overlay(
                    VStack(spacing: 1.5) {
                        Rectangle()
                            .fill(NewspaperPalette.ink.opacity(0.8))
                            .frame(width: 9, height: 1.5)
                        Rectangle()
                            .fill(NewspaperPalette.mutedInk.opacity(0.55))
                            .frame(width: 8, height: 1)
                        Rectangle()
                            .fill(NewspaperPalette.mutedInk.opacity(0.55))
                            .frame(width: 9, height: 1)
                    }
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.75)
                )
            Text("Newsprint page")
                .font(AppTypography.interface(11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Newsprint page background")
        .accessibilityValue("Fixed")
        .modifier(CheckFrameProbe(name: "newspaper-background-page"))
    }

    /// The fixed Native Apps board: a dark swatch with a grey bubble and a
    /// blue one, and its name.
    private var nativeBoardTag: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(NativePalette.background)
                .frame(width: 14, height: 14)
                .overlay(
                    VStack(alignment: .leading, spacing: 1.5) {
                        Capsule()
                            .fill(NativePalette.incoming)
                            .frame(width: 6, height: 3)
                        HStack(spacing: 1.5) {
                            Spacer(minLength: 0)
                            Capsule()
                                .fill(NativePalette.outgoing)
                                .frame(width: 6, height: 3)
                        }
                        .frame(width: 10)
                    }
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.75)
                )
            Text("Chat board")
                .font(AppTypography.interface(11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chat board background")
        .accessibilityValue("Fixed")
        .modifier(CheckFrameProbe(name: "native-background-screen"))
    }

    private var desktopToggle: some View {
        Toggle("Lyrics on the desktop", isOn: $settings.showLyricsOnDesktop)
            .toggleStyle(.switch)
    }

    private var flowersPicker: some View {
        FlowersBackdropPicker(
            selection: $settings.flowersBackdrop,
            cover: previewCover,
            artwork: player.track?.artwork
        )
    }

    /// The sleeve colours the picker shows and the caption names. Empty when
    /// the player has no artwork, which is not the same as an album match.
    private var previewCover: [Color] {
        AlbumPalette.colors(for: player.track, theme: settings.lyricsTheme).cover
    }

    /// The colour the Album option would pick right now, so its swatch shows
    /// the current cover rather than a generic accent.
    private var previewAccent: Color {
        AlbumPalette.colors(for: player.track, theme: settings.lyricsTheme).accent
    }
}

/// Type Garden's paper row: ten papers, then the album match. A paper is the
/// outer circle and its rose the dot, as in the style's own picker.
struct FlowersBackdropPicker: View {
    @Binding var selection: FlowersBackdrop
    let cover: [Color]
    let artwork: NSImage?

    var body: some View {
        HStack(spacing: 3) {
            ForEach(FlowersBackdrop.gardens) { choice in
                Button {
                    selection = choice
                } label: {
                    FlowersPaperSwatch(
                        palette: FlowersPalette.resolved(choice, cover: cover),
                        selected: selection == choice
                    )
                }
                .buttonStyle(.plain)
                .help(choice.title)
                .accessibilityLabel(choice.title)
            }

            Button {
                selection = .album
            } label: {
                HStack(spacing: 4) {
                    FlowersAlbumSwatch(cover: cover, artwork: artwork, selected: selection == .album)
                    Text("Cover")
                        .font(AppTypography.interface(10, weight: .medium))
                        .foregroundStyle(selection == .album ? Color.primary : Color.secondary)
                        .padding(.trailing, 2)
                }
            }
            .buttonStyle(.plain)
            .help(FlowersBackdrop.album.title)
            .accessibilityLabel(FlowersBackdrop.album.title)
        }
        .padding(4)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.15), lineWidth: 1))
        // The pill keeps its full width: a squeezed label would otherwise wrap
        // into a tall invisible column instead of making the row fall back.
        .fixedSize(horizontal: true, vertical: false)
    }
}

private struct FlowersPaperSwatch: View {
    let palette: FlowersPalette
    let selected: Bool

    var body: some View {
        ZStack {
            Circle().fill(palette.background)
            Circle().fill(palette.rose).frame(width: 7, height: 7)
        }
        .frame(width: 17, height: 17)
        .overlay(Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        .padding(2)
        .overlay(Circle().strokeBorder(selected ? Color.primary : .clear, lineWidth: 2))
        .contentShape(Circle())
    }
}

/// The cover match, shown as the sleeve itself when there is one, and as the
/// sleeve's colours when there is not. The sparkle marks it as the automatic
/// choice rather than another paper.
private struct FlowersAlbumSwatch: View {
    let cover: [Color]
    let artwork: NSImage?
    let selected: Bool

    var body: some View {
        Group {
            if let artwork {
                Image(nsImage: artwork)
                    .resizable()
                    .scaledToFill()
            } else if cover.isEmpty {
                ZStack {
                    Color(white: 0.28)
                    Image(systemName: "photo")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            } else {
                AngularGradient(colors: cover + [cover[0]], center: .center)
            }
        }
        .frame(width: 17, height: 17)
        .clipShape(Circle())
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "sparkles")
                .font(.system(size: 6, weight: .bold))
                .foregroundStyle(.white)
                .padding(2)
                .background(Circle().fill(.black.opacity(0.7)))
                .offset(x: 2, y: 2)
        }
        .overlay(Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        .padding(2)
        .overlay(Circle().strokeBorder(selected ? Color.primary : .clear, lineWidth: 2))
        .contentShape(Circle())
    }
}

struct GeneralPane: View {
    @ObservedObject var player: NowPlayingService
    @ObservedObject var lyrics: LyricsService
    @ObservedObject var settings: AppSettings
    @ObservedObject var api: APIClient

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PaneTitle(title: "General", subtitle: "Notch Player 0.1.0 (local build)")

            // The Dashboard colour, lyric clock and local .lrc folder live
            // here now: the Dashboard's Settings section is where the player's
            // preferences sit, while the Lyrics page is only how the words look.
            GroupBox {
                VStack(alignment: .leading, spacing: 16) {
                    DashboardColorPicker(
                        selection: $settings.dashboardColor,
                        albumSwatch: albumSwatch
                    )
                    Divider()
                    lyricOffset
                    Divider()
                    localLyrics
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            } label: {
                DashboardSectionLabel(title: "Settings")
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No gate in this build.")
                        .font(AppTypography.interface(12, weight: .medium))
                    Text("The activation and check calls exist and are exercised against the local stub, but nothing is enforced.")
                        .font(AppTypography.interface(11))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            } label: {
                DashboardSectionLabel(title: "Licence")
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Base URL", text: $settings.apiBase)
                        .textFieldStyle(.roundedBorder)
                        .font(AppTypography.interface(12))
                    HStack {
                        Button("Check stub") {
                            Task { await api.smokeCheck() }
                        }
                        Text(api.status)
                            .font(AppTypography.interface(11))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(6)
            } label: {
                DashboardSectionLabel(title: "Stub API")
            }

            Spacer(minLength: 0)

            HStack {
                Button("Quit Notch Player") { NSApp.terminate(nil) }
                Spacer()
                Text(DeviceID.current)
                    .font(AppTypography.interface(10))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
    }

    private var albumSwatch: Color? {
        DashboardAppearance.albumSwatch(for: player.track)
    }

    /// The lyric clock, still the one value the menu's Earlier/Later entries
    /// move: a stream whose progress runs late is lined up by shifting the
    /// words rather than the player.
    private var lyricOffset: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Offset")
                .font(AppTypography.interface(12, weight: .medium))
                .accessibilityHidden(true)

            HStack(spacing: 10) {
                // The offset is one owner's value, so the stepper writes it
                // through a binding, not a projection.
                Stepper(
                    value: Binding(
                        get: { settings.lyricOffset },
                        set: { settings.lyricOffset = $0 }
                    ),
                    in: LyricTiming.offsetRange,
                    step: LyricTiming.offsetStep
                ) {
                    Text(offsetText)
                        .font(AppTypography.interface(12))
                        .monospacedDigit()
                }
                .fixedSize()

                Button("Reset") { settings.lyricOffset = 0 }
                    .disabled(settings.lyricOffset == 0)
            }

            Text("Moves the words up to half a second earlier or later, for a stream whose progress runs late; the stage, the island and the Lyrics preview all follow it. Command-[ and Command-] do the same from the menu.")
                .font(AppTypography.interface(11))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Offset")
    }

    /// Where the words come from when the online lookup is not what the
    /// listener wants: a .lrc beside the track, then this folder, then online.
    private var localLyrics: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Local lyrics")
                .font(AppTypography.interface(12, weight: .medium))
                .accessibilityHidden(true)

            Text("A .lrc file saved next to a Music track is used automatically. Files named “Artist - Title.lrc” or “Title.lrc” in this folder are used next, before the online lookup.")
                .font(AppTypography.interface(11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Text(sourceLine)
                .font(AppTypography.interface(10))
                .foregroundStyle(.tertiary)

            HStack(spacing: 8) {
                Text(settings.lyricsFolder)
                    .font(AppTypography.interface(10))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 0)

                Button("Choose…") { chooseLyricsFolder() }
                Button("Open") { openLyricsFolder() }
                Button("Reload") {
                    Task { await lyrics.reload(for: player.track, folder: settings.lyricsFolder) }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Local lyrics")
    }

    /// The offset as the menu shows it: the shift itself, not a slider's
    /// fraction, so both places name one clock.
    private var offsetText: String {
        settings.lyricOffset == 0
            ? "±0.0 s"
            : String(format: "%+.1f s", settings.lyricOffset)
    }

    private var sourceLine: String {
        switch lyrics.source {
        case .local: return "Using a local .lrc for the current track."
        case .cache: return "Using cached lyrics for the current track."
        case .online: return "Using lyrics from LRCLIB for the current track."
        case .netEase: return "Using lyrics from NetEase Cloud Music for the current track."
        case .kugou: return "Using lyrics from Kugou Music for the current track."
        case nil:
            if !lyrics.status.isEmpty { return lyrics.status }
            return "No lyrics loaded for the current track."
        }
    }

    private func chooseLyricsFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Use Folder"
        panel.directoryURL = URL(fileURLWithPath: settings.lyricsFolder, isDirectory: true)
        if panel.runModal() == .OK, let url = panel.url {
            settings.lyricsFolder = url.path
        }
    }

    private func openLyricsFolder() {
        let url = URL(fileURLWithPath: settings.lyricsFolder, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }
}

struct ComingSoonPane: View {
    let pane: Pane

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PaneTitle(title: pane.title)
            Text("Not in this build yet.")
                .font(AppTypography.interface(13))
                .foregroundStyle(.secondary)
            Text("This milestone covers the island, Now Playing and every lyric style. The rest of the Dashboard is here so the shape of the app matches the real one.")
                .font(AppTypography.interface(11))
                .foregroundStyle(.tertiary)
        }
    }
}
