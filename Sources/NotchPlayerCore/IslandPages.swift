import SwiftUI

struct IslandPageSwitcher: View {
    /// The switcher's height, for the window that has to fit it.
    static let height: CGFloat = 18

    @Binding var page: IslandPage

    var body: some View {
        HStack(spacing: 6) {
            button(.nowPlaying, symbol: "music.note", label: "Now playing")
            button(.lyrics, symbol: "text.quote", label: "Lyrics")
        }
        .frame(height: Self.height)
    }

    private func button(_ target: IslandPage, symbol: String, label: String) -> some View {
        Button {
            page = target
        } label: {
            ZStack {
                Capsule()
                    .fill(.white.opacity(page == target ? 0.16 : 0))
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(page == target ? 0.95 : 0.4))
            }
            .frame(width: 32, height: Self.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

struct IslandLyricsPage: View {
    let track: Track?
    let lines: [LyricLine]
    let status: String
    let style: LyricsStyle
    let theme: LyricsTheme
    let colors: AlbumPalette.AlbumColors
    /// The garden's paper and ink when Flowers is drawn; the lyric theme still
    /// dresses every other style.
    var flowers: FlowersPalette? = nil
    /// The sky under Clouds, when the listener picked it.
    var clouds: CloudsSky? = nil
    /// The code language the Terminal style types in; the other styles
    /// ignore it.
    var terminalLanguage: TerminalLanguage = .python
    /// The face the Stars labels take; the other styles ignore it.
    var starsFont: StarsFont = .rounded
    let source: LyricsSource?
    /// The listener's shift on the lyric clock, so the island's page follows
    /// the same clock as the stage and the preview.
    var offset: Double = 0
    let position: (Date) -> Double
    var interval: Double = 1.0 / 30.0
    /// A flat backdrop for a caller that measures the card's ink instead of
    /// looking at it, such as the visual matrix. The app leaves this nil and
    /// paints the cabinet screen.
    var arcadeBackdrop: AnyShapeStyle? = nil

    private var isArcade: Bool { style == .arcade }
    private var isTerminal: Bool { style == .terminal }
    private var isNewspaper: Bool { style == .newspaper }
    private var isNative: Bool { style == .native }

    private var flowersPalette: FlowersPalette? {
        style == .flowers ? flowers ?? FlowersPalette.themeDefault(theme) : nil
    }

    private var ink: Color {
        if isArcade { return .white }
        if isTerminal { return TerminalPalette.text }
        if isNewspaper { return NewspaperPalette.ink }
        if isNative { return NativePalette.ink }
        return clouds?.ink ?? flowersPalette?.ink ?? theme.foreground
    }
    private var backdrop: Color {
        if isArcade { return ArcadePalette.base }
        if isTerminal { return TerminalPalette.background }
        if isNewspaper { return NewspaperPalette.paper }
        if isNative { return NativePalette.background }
        return flowersPalette?.background ?? theme.background
    }

    /// The card's paper: the sky's own gradient when Clouds chose it, the
    /// garden paper for Flowers, the cabinet for Arcade, and the flat lyric
    /// theme otherwise.
    private var backdropStyle: AnyShapeStyle {
        clouds.map { AnyShapeStyle($0.gradient) } ?? AnyShapeStyle(backdrop)
    }

    var body: some View {
        ZStack {
            if isArcade, let arcadeBackdrop {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(arcadeBackdrop)
            } else if isArcade {
                ArcadeScreen()
            } else if isNewspaper {
                NewspaperBackdrop()
            } else if isNative {
                Rectangle().fill(NativePalette.background)
            } else {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(backdropStyle)
            }

            if !lines.isEmpty {
                LyricsCanvas(
                    lines: lines,
                    style: style,
                    theme: theme,
                    colors: colors,
                    flowers: flowersPalette,
                    clouds: clouds,
                    terminalLanguage: terminalLanguage,
                    starsFont: starsFont,
                    offset: offset,
                    position: position,
                    trackTitle: track?.title,
                    trackArtist: track?.artist,
                    interval: interval
                )
                .padding(.top, isArcade || isTerminal || isNewspaper || isNative ? 0 : 10)
            } else {
                messageView
            }

            VStack {
                HStack(spacing: 6) {
                    Text(style.title.uppercased())
                        .font(isArcade
                            ? AppTypography.arcade(7)
                            : AppTypography.interface(8, weight: .semibold))
                        .kerning(isArcade ? 0.4 : 0.8)
                        .foregroundStyle(isArcade
                            ? ArcadePalette.accent
                            : clouds?.chrome ?? ink.opacity(0.4))

                    if source == .local {
                        LyricBadge(text: "LOCAL", ink: ink, sky: clouds)
                    }

                    // The sample must never read as a real player.
                    if track?.source == .sample {
                        LyricBadge(text: "DEMO", ink: ink, sky: clouds)
                    }

                    Spacer(minLength: 0)

                    if let title = track?.title {
                        Text(title)
                            .font(AppTypography.interface(8, weight: .medium))
                            .foregroundStyle(clouds?.chrome.opacity(0.9) ?? ink.opacity(0.3))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.top, 7)

                Spacer(minLength: 0)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    /// The status line. On the sky it sits on a white cloud chip: the card's
    /// navy at 55% is about 1.6:1 on the zenith, which is not a line anyone can
    /// read — and it is where a denied Automation permission is explained.
    @ViewBuilder
    private var messageView: some View {
        let label = Text(message)
            .font(AppTypography.interface(12, weight: .medium))
            .multilineTextAlignment(.center)
        if isArcade {
            label
                .foregroundStyle(Color.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(Color.black.opacity(0.68)))
                .overlay(
                    Capsule().strokeBorder(ArcadePalette.accent.opacity(0.55), lineWidth: 1)
                )
                .padding(.horizontal, 18)
        } else if let clouds {
            label
                .foregroundStyle(clouds.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(clouds.chrome))
                .padding(.horizontal, 18)
        } else {
            label
                .foregroundStyle(ink.opacity(0.55))
                .padding(.horizontal, 18)
        }
    }

    private var message: String {
        // With no track at all, the status may still explain why (for example a
        // denied Automation permission), so prefer it over the generic prompt.
        if track == nil { return status.isEmpty ? "Play a track to see its lyrics" : status }
        return status.isEmpty ? "Looking for lyrics…" : status
    }
}

/// The small tag beside the style name: local files, or the sample track.
struct LyricBadge: View {
    let text: String
    let ink: Color
    /// The sky, when the badge sits on it: white on a navy pill, because the
    /// card ink at 45% is lost in the blue.
    var sky: CloudsSky? = nil

    var body: some View {
        Text(text)
            .font(AppTypography.interface(7, weight: .bold))
            .kerning(0.6)
            .foregroundStyle(sky?.chrome ?? ink.opacity(0.45))
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(Capsule().fill(sky?.rim.opacity(0.32) ?? ink.opacity(0.12)))
    }
}
