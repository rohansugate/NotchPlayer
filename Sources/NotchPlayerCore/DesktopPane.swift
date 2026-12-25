import SwiftUI
import Combine

/// The desktop list, kept up to date while the page is open. The publishers
/// live here rather than in the view: a view is rebuilt on every parent render,
/// which would restart a timer held in it and it would never fire.
@MainActor
final class DesktopWatch: ObservableObject {
    @Published private(set) var displays: [Spaces.Display]?

    private let settings: AppSettings
    private var cancellables: Set<AnyCancellable> = []

    init(settings: AppSettings) {
        self.settings = settings
        refresh()

        // Switching desktops is the event the page is about.
        NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.activeSpaceDidChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)

        // Adding or removing a desktop in Mission Control need not change the
        // active one, and SkyLight does not announce it.
        Timer.publish(every: 1.5, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)
    }

    func refresh() {
        let displays = Spaces.displays()
        self.displays = displays

        // A desktop removed in Mission Control cannot keep the lyrics.
        guard let displays, !displays.isEmpty else { return }
        let pinned = settings.pinnedSpace
        let exists = displays.contains { $0.desktops.ids.contains(pinned) }
        if !exists {
            settings.pinnedSpace = Spaces.currentSpace() ?? displays[0].desktops.ids[0]
        }
    }
}

struct DesktopPane: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var player: NowPlayingService
    @StateObject private var watch: DesktopWatch

    init(settings: AppSettings, player: NowPlayingService) {
        self.settings = settings
        self.player = player
        _watch = StateObject(wrappedValue: DesktopWatch(settings: settings))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PaneTitle(title: "Desktop", subtitle: "Where the desktop lyrics and album art live")

            albumArtSection

            if let displays = watch.displays {
                let total = displays.reduce(0) { $0 + $1.desktops.count }
                VStack(alignment: .leading, spacing: 8) {
                    Text(
                        "You have \(total) desktop\(total == 1 ? "" : "s")"
                            + (displays.count == 1 ? " on this display. Click one to keep the lyrics there." : ". Click one to keep the lyrics there.")
                    )
                    .font(AppTypography.interface(12, weight: .medium))

                    ForEach(displays, id: \.id) { display in
                        HStack(spacing: 6) {
                            if displays.count > 1 {
                                Text(display.name)
                                    .font(AppTypography.interface(11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .frame(width: 140, alignment: .leading)
                                    .truncationMode(.tail)
                            }
                            ForEach(1...display.desktops.count, id: \.self) { number in
                                Button {
                                    pick(display, number)
                                } label: {
                                    capsule(display, number)
                                }
                                .buttonStyle(.plain)
                                .help("Keep the lyrics on desktop \(number)")
                            }
                            Spacer(minLength: 0)
                            Text(status(of: display))
                                .font(AppTypography.interface(11))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            } else {
                Text("The desktop count is unavailable: SkyLight did not answer.")
                    .font(AppTypography.interface(11))
                    .foregroundStyle(.tertiary)
            }

            VStack(spacing: 8) {
                ForEach(LyricsDesktop.allCases) { desktop in
                    Button {
                        choose(desktop)
                    } label: {
                        SelectableCard(selected: settings.lyricsDesktop == desktop) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(title(of: desktop))
                                    .font(AppTypography.interface(13, weight: .semibold))
                                Text(subtitle(of: desktop))
                                    .font(AppTypography.interface(11))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            Text(
                "Click a number to keep the lyrics on that desktop: they stay there when you switch away, "
                    + "and Follow moves them with you to the showing desktop on the display you use instead. "
                    + "All shows them on every desktop of every display at once. "
                    + "The island itself keeps showing on every desktop."
            )
            .font(AppTypography.interface(11))
            .foregroundStyle(.tertiary)
        }
        .onAppear { watch.refresh() }
    }

    /// The desktop album art is its own layer, not a lyric style: it can stay
    /// on the desktop with the lyrics switch off, so only the art shows.
    private var albumArtSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Album art")
                .font(AppTypography.interface(12, weight: .medium))
                .foregroundStyle(.secondary)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    albumArtPicker
                    Spacer(minLength: 8)
                    desktopLyricsToggle
                }
                VStack(alignment: .leading, spacing: 10) {
                    albumArtPicker
                    desktopLyricsToggle
                }
            }

            if settings.albumArtMode == .custom {
                HStack(spacing: 10) {
                    Text("Blur")
                        .font(AppTypography.interface(11, weight: .medium))
                        .frame(width: 36, alignment: .leading)

                    Slider(
                        value: Binding(
                            get: { settings.albumBlur },
                            set: { settings.albumBlur = $0 }
                        ),
                        in: AppSettings.albumBlurRange,
                        step: 1
                    )
                    .controlSize(.small)
                    .accessibilityLabel("Blur amount")
                    .accessibilityValue("\(Int(settings.albumBlur)) percent")
                    .modifier(CheckFrameProbe(name: "album-art-blur"))

                    Text("\(Int(settings.albumBlur))%")
                        .font(AppTypography.interface(10))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 38, alignment: .trailing)
                }
            }

            Text(albumArtCaption)
                .font(AppTypography.interface(11))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .modifier(CheckFrameProbe(name: "album-art-row"))
    }

    private var albumArtPicker: some View {
        AlbumArtPicker(
            selection: $settings.albumArtMode,
            artwork: player.track?.artwork,
            fallback: albumArtFallback
        )
    }

    private var desktopLyricsToggle: some View {
        Toggle("Lyrics on the desktop", isOn: $settings.showLyricsOnDesktop)
            .toggleStyle(.switch)
    }

    /// The colours the stage uses when a track has no sleeve yet.
    private var albumArtFallback: [Color] {
        AlbumPalette.colors(for: player.track, theme: .black).papers
    }

    private var albumArtCaption: String {
        guard settings.albumArtMode != .off else {
            return "Put the album cover, a blurred cover with a custom blur, or a spinning vinyl record on the desktop as a background, behind your windows and icons. Turn off “Lyrics on the desktop” for art only."
        }
        let custom = settings.albumArtMode == .custom
            ? "Drag the slider to set how soft the cover is. "
            : ""
        if !settings.showLyricsOnDesktop {
            return custom + "Only the album art shows on the desktop, with no lyric words."
        }
        return custom + "The album art fills the desktop as the background, with the lyrics on top. Turn off “Lyrics on the desktop” for art only."
    }

    /// A desktop number: filled when the lyrics are kept there, ringed when it
    /// is the one showing now.
    private func capsule(_ display: Spaces.Display, _ number: Int) -> some View {
        let space = display.desktops.ids[number - 1]
        let kept = settings.lyricsDesktop == .desktop && settings.pinnedSpace == space
        let showing = display.desktops.current == number
        return Text("\(number)")
            .font(AppTypography.interface(11, weight: kept ? .semibold : .medium))
            .foregroundStyle(kept || showing ? Color.primary : Color.secondary)
            .frame(width: 26, height: 22)
            .background(
                Capsule().fill(
                    kept
                        ? Color.accentColor.opacity(0.28)
                        : Color.secondary.opacity(showing ? 0.16 : 0.08)
                )
            )
            .overlay(
                Capsule().strokeBorder(
                    Color.accentColor,
                    lineWidth: showing && !kept ? 1 : 0
                )
            )
    }

    private func status(of display: Spaces.Display) -> String {
        guard let current = display.desktops.current else { return "in a full-screen app" }
        return "now on \(current)"
    }

    /// The pinned card names the desktop only while it is the choice in force;
    /// otherwise it is the plain card that clicking a number switches to.
    private func title(of desktop: LyricsDesktop) -> String {
        guard desktop == .desktop, settings.lyricsDesktop == .desktop,
              let found = Spaces.desktop(of: settings.pinnedSpace) else {
            return desktop.title
        }
        return "Desktop \(found.number)"
    }

    private func subtitle(of desktop: LyricsDesktop) -> String {
        guard desktop == .desktop, settings.lyricsDesktop == .desktop,
              let found = Spaces.desktop(of: settings.pinnedSpace) else {
            return desktop.subtitle
        }
        return "The lyrics stay on desktop \(found.number), even when you switch away."
    }

    private func pick(_ display: Spaces.Display, _ number: Int) {
        settings.pinnedSpace = display.desktops.ids[number - 1]
        settings.lyricsDesktop = .desktop
    }

    private func choose(_ desktop: LyricsDesktop) {
        if desktop == .desktop, !(settings.lyricsDesktop == .desktop) {
            // Choosing the card rather than a number means "the one I am on".
            settings.pinnedSpace = Spaces.currentSpace() ?? settings.pinnedSpace
        }
        settings.lyricsDesktop = desktop
    }
}

/// The Desktop page's Album art row: Off, Cover, Blur, Custom and Vinyl. Each
/// swatch previews the choice, using the current sleeve when there is one.
struct AlbumArtPicker: View {
    @Binding var selection: AlbumArtMode
    let artwork: NSImage?
    let fallback: [Color]
    @FocusState private var focusedChoice: AlbumArtMode?

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AlbumArtMode.allCases) { choice in
                choiceButton(choice)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Album art")
    }

    private func choiceButton(_ choice: AlbumArtMode) -> some View {
        let selected = selection == choice
        let focused = focusedChoice == choice
        return Button {
            selection = choice
        } label: {
            choiceLabel(choice, selected: selected, focused: focused)
        }
        .buttonStyle(.plain)
        .focusable()
        .focused($focusedChoice, equals: choice)
        .help(choice.detail)
        .accessibilityLabel(choice.detail)
        .accessibilityValue(selected ? "Selected" : "")
    }

    private func choiceLabel(
        _ choice: AlbumArtMode,
        selected: Bool,
        focused: Bool
    ) -> some View {
        let fill = selected
            ? Color.accentColor.opacity(0.16)
            : Color.primary.opacity(0.06)
        let stroke = focused || selected
            ? Color.accentColor
            : Color.primary.opacity(0.12)
        let lineWidth: CGFloat = focused ? 2.5 : (selected ? 1.5 : 1)
        return HStack(spacing: 5) {
            swatch(choice)
            Text(choice.title)
                .font(AppTypography.interface(10, weight: .medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(fill)
        )
        .modifier(CheckFrameProbe(name: "album-art-\(choice.rawValue)"))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(stroke, lineWidth: lineWidth)
        )
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private func swatch(_ choice: AlbumArtMode) -> some View {
        switch choice {
        case .off:
            Image(systemName: "circle.slash")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 14, height: 14)
        case .cover:
            coverSwatch(blurred: false)
        case .blur, .custom:
            coverSwatch(blurred: true)
        case .vinyl:
            vinylSwatch
        }
    }

    /// The sleeve on a small rounded tile, sharp for Cover and blurred for
    /// Blur. Without artwork the sleeve's sampled colours stand in.
    private func coverSwatch(blurred: Bool) -> some View {
        ZStack {
            if let artwork {
                Image(nsImage: artwork)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 16, height: 16)
                    .blur(radius: blurred ? 2.4 : 0)
            } else {
                Rectangle()
                    .fill(swatchGradient)
                    .frame(width: 16, height: 16)
                    .blur(radius: blurred ? 2.4 : 0)
            }
        }
        .frame(width: 14, height: 14)
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.75)
        )
    }

    /// A miniature record: dark disc, fine groove ring and the sleeve as the
    /// centre label.
    private var vinylSwatch: some View {
        ZStack {
            Circle().fill(Color(white: 0.12))
            Circle()
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5)
                .padding(1.5)
            Group {
                if let artwork {
                    Image(nsImage: artwork)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    Rectangle().fill(swatchGradient)
                }
            }
            .frame(width: 7, height: 7)
            .clipShape(Circle())
            Circle().fill(Color.black).frame(width: 1.5, height: 1.5)
        }
        .frame(width: 14, height: 14)
        .overlay(Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.75))
    }

    private var swatchGradient: LinearGradient {
        let base = fallback.isEmpty
            ? [Color(white: 0.45), Color(white: 0.16)]
            : fallback
        return LinearGradient(
            colors: base,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
