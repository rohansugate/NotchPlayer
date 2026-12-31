import SwiftUI

/// The island's content: the hover row, the player card and the lyric page,
/// drawn below the physical notch. The geometry that sizes the window lives in
/// `IslandMetrics.swift`.
struct IslandView: View {
    @ObservedObject var player: NowPlayingService
    @ObservedObject var settings: AppSettings
    @ObservedObject var state: IslandState
    @ObservedObject var lyrics: LyricsService
    @ObservedObject var headphones: HeadphonesMonitor

    private var shape: AnyShape {
        switch settings.islandShape {
        case .classic:
            return AnyShape(UnevenRoundedRectangle(
                bottomLeadingRadius: 16,
                bottomTrailingRadius: 16,
                style: .continuous
            ))
        case .floating:
            return AnyShape(Capsule(style: .continuous))
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let band = state.notchInset
            let width = barWidth(for: geometry.size.width)
            ZStack(alignment: .bottom) {
                content
                    .frame(width: width, height: max(0, geometry.size.height - band))
            }
            .frame(width: width, height: geometry.size.height, alignment: .bottom)
            .overlay(alignment: .topLeading) {
                if switcherInBand {
                    IslandPageSwitcher(page: $state.page)
                        .padding(.leading, 14)
                        .frame(height: band, alignment: .center)
                }
            }
            .background(Color.black)
            .clipShape(shape)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onHover { inside in
                // Hovering peeks; an open card stays open so it can be read
                // with the mouse away.
                state.hover(inside, demo: player.isDemo)
            }
            .onTapGesture {
                // Taps on the open card belong to its transport buttons, so it
                // stays open through a stray click and closes from the status
                // menu's Hide Notch instead.
                state.tap()
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.86), value: state.mode)
    }

    /// The page dots sit in the notch band; without a band they sit under the
    /// card.
    private var switcherInBand: Bool {
        state.mode == .open && IslandMetrics.switcherInBand(notchHeight: state.notchInset)
    }

    /// The lyric page's own colours: the garden's palette when Flowers is
    /// selected, the album's colours either way.
    private var lyricsLook: LyricsLook {
        LyricsLook(
            style: settings.lyricsStyle,
            theme: settings.lyricsTheme,
            backdrop: settings.flowersBackdrop,
            track: player.track,
            accent: settings.lyricAccent,
            cloudsBackdrop: settings.cloudsBackdrop
        )
    }

    private func barWidth(for windowWidth: CGFloat) -> CGFloat {
        guard settings.islandShape == .classic, state.mode == .collapsed else { return windowWidth }
        return max(0, windowWidth - 2 * IslandMetrics.hoverInset)
    }

    @ViewBuilder
    private var content: some View {
        switch state.mode {
        case .collapsed:
            Color.clear
        case .peek:
            peekRow.padding(.horizontal, IslandCardMetrics.padding)
        case .moment:
            momentRow.padding(.horizontal, IslandCardMetrics.padding)
        case .open:
            VStack(spacing: IslandCardMetrics.switcherGap) {
                Group {
                    switch state.page {
                    case .nowPlaying:
                        openCard
                    case .lyrics:
                        let look = lyricsLook
                        IslandLyricsPage(
                            track: player.track,
                            lines: shownLines(lyrics, player),
                            status: player.hint ?? lyrics.status,
                            style: settings.lyricsStyle,
                            theme: settings.lyricsTheme,
                            colors: look.colors,
                            flowers: look.flowers,
                            clouds: look.clouds,
                            terminalLanguage: settings.terminalLanguage,
                            starsFont: settings.starsFont,
                            source: lyrics.source,
                            offset: settings.lyricOffset,
                            position: { player.position(at: $0) },
                            interval: player.track?.isPlaying == true ? 1.0 / 30.0 : 1.0
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if !switcherInBand {
                    IslandPageSwitcher(page: $state.page)
                }
            }
            .padding(IslandCardMetrics.padding)
        }
    }

    private var peekRow: some View {
        HStack(spacing: 9) {
            artwork(size: 22, radius: 5)
            songText(titleSize: 12, artistSize: 10, spacing: 1)
            Spacer(minLength: 0)
            if player.track?.isPlaying == true {
                bars
            }
        }
    }

    /// The headphone moment: the art turns, and the name and battery sit
    /// beside it for a few seconds after the pair connects.
    private var momentRow: some View {
        let moment = state.moment?.device
        let name = moment?.name ?? "Headphones"
        let status = moment?.statusText ?? "Connected"
        return HStack(spacing: 10) {
            HeadphonesArt(turning: true, size: 34, tint: .white)
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(AppTypography.interface(12, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(status)
                    .font(AppTypography.interface(9))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(name), \(status)")
    }

    /// The song over its artist: the same pair in the hover row and the card,
    /// at the two sizes.
    private func songText(titleSize: CGFloat, artistSize: CGFloat, spacing: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            Text(player.track?.title ?? "Nothing playing")
                .font(AppTypography.interface(titleSize, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            Text(player.track?.artist ?? "Play something in Music, Spotify or Amazon Music")
                .font(AppTypography.interface(artistSize))
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
        }
    }

    /// The player card layout: the art and the song at the top, the times and
    /// the bar across the whole card, then the transport centred under them.
    private var openCard: some View {
        VStack(spacing: IslandCardMetrics.spacing) {
            HStack(alignment: .center, spacing: 14) {
                artwork(size: settings.coverSize.artSide, radius: 9)

                VStack(alignment: .leading, spacing: 5) {
                    songText(titleSize: 15, artistSize: 12, spacing: 5)

                    if let hint = player.hint {
                        Text(hint)
                            .font(AppTypography.interface(9))
                            .foregroundStyle(.orange.opacity(0.9))
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: 0)

                if player.track?.isPlaying == true, headphones.device != nil {
                    HeadphonesArt(
                        turning: settings.headphonePlayerStyle == .turning,
                        size: 22,
                        tint: .white
                    )
                    .accessibilityLabel("Playing in \(headphones.device?.name ?? "headphones")")
                }

                if player.track?.isPlaying == true {
                    bars
                }
            }

            progressRow

            TransportRow(player: player, tint: .white, spacing: 40)
                .frame(maxWidth: .infinity)
        }
    }

    private var progressRow: some View {
        HStack(spacing: 10) {
            Text(clock(Int(player.position())))
                .font(AppTypography.interface(11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .monospacedDigit()
            progressBar
            Text(clock(Int(player.track?.duration ?? 0)))
                .font(AppTypography.interface(11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .monospacedDigit()
        }
    }

    private var progressBar: some View {
        GeometryReader { geo in
            // Same playhead as the clock: the interpolated position, not the
            // last polled one, or the bar and the clock disagree.
            let duration = player.track?.duration ?? 0
            let progress = duration > 0 ? min(max(player.position() / duration, 0), 1) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.16))
                Capsule()
                    .fill(.white.opacity(0.85))
                    .frame(width: max(0, geo.size.width * progress))
            }
        }
        .frame(height: 3)
    }

    @ViewBuilder
    private func artwork(size: CGFloat, radius: CGFloat) -> some View {
        if let image = player.track?.artwork {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(.white.opacity(0.1))
                .frame(width: size, height: size)
                .overlay(
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.34))
                        .foregroundStyle(.white.opacity(0.35))
                )
        }
    }

    /// The equalizer beside the song, the same in the hover row and the card.
    private var bars: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                Capsule()
                    .fill(.white.opacity(0.7))
                    .frame(width: 2, height: CGFloat(7 + index * 4))
            }
        }
    }

    private func clock(_ seconds: Int) -> String {
        "\(seconds / 60):" + String(format: "%02d", seconds % 60)
    }
}
