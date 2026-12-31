import AppKit
import SwiftUI

/// The Beat Glow page: the switch, the four light styles and what the feature
/// listens to. Picking a style redraws the real edge light at once, so the
/// screen behind the Dashboard is the preview.
struct BeatGlowPane: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var beatGlow: BeatGlowController

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PaneTitle(
                title: "Beat Glow",
                subtitle: "Light on your screen, flaring to the beat"
            )

            switchCard

            if settings.beatGlowEnabled {
                statusRow
            }

            BeatGlowStylePicker(
                selection: $settings.beatGlowStyle,
                paused: !settings.dashboardVisible,
                isEnabled: settings.beatGlowEnabled,
                tint: beatGlow.tint
            )

            Text("Listening starts only when the switch is on. It reads the loudness of Music, Spotify and Amazon Music and records nothing.")
                .font(AppTypography.interface(11))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { beatGlow.start() }
    }

    private var switchCard: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Show on the screen")
                    .font(AppTypography.interface(13, weight: .semibold))
                Text("The light runs round the screen's edges, under your windows and above the wallpaper.")
                    .font(AppTypography.interface(11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Toggle("", isOn: $settings.beatGlowEnabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .accessibilityLabel("Beat Glow")
                .accessibilityHint("Draws light on the screen's edges, flaring to the music.")
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var statusRow: some View {
        switch beatGlow.status {
        case .off:
            EmptyView()

        case .starting:
            statusLine(
                symbol: "waveform",
                tint: .secondary,
                title: "Listening…",
                detail: "The audio tap takes a moment to start."
            )

        case .waiting:
            statusLine(
                symbol: "clock",
                tint: .orange,
                title: "Waiting for Music, Spotify or Amazon Music",
                detail: "Open a player and start a song; the light picks it up."
            )

        case .running(let apps):
            statusLine(
                symbol: "waveform",
                tint: .green,
                title: "Listening to \(apps)",
                detail: "Only the loudness is read."
            )

        case .noAudioPermission:
            VStack(alignment: .leading, spacing: 8) {
                statusLine(
                    symbol: "exclamationmark.triangle.fill",
                    tint: .orange,
                    title: "Beat Glow can't hear your music",
                    detail: "Allow Notch Player under Screen & System Audio Recording in System Settings, then try again."
                )
                HStack(spacing: 8) {
                    Button("Open System Settings…") { openAudioSettings() }
                    Button("Try Again") { beatGlow.retry() }
                }
                .padding(.leading, 21)
            }

        case .failed(let message):
            VStack(alignment: .leading, spacing: 8) {
                statusLine(
                    symbol: "exclamationmark.triangle.fill",
                    tint: .red,
                    title: "The light isn't listening",
                    detail: message
                )
                Button("Try Again") { beatGlow.retry() }
                    .padding(.leading, 21)
            }
        }
    }

    private func statusLine(
        symbol: String,
        tint: Color,
        title: String,
        detail: String
    ) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 14, height: 14)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AppTypography.interface(11, weight: .medium))
                Text(detail)
                    .font(AppTypography.interface(10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The same pane Sound uses for its denied tap: the permission lives under
    /// Screen & System Audio Recording, not Automation.
    private func openAudioSettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        ) else { return }
        NSWorkspace.shared.open(url)
    }
}

/// The Style row from the picker: four screens, each lit the way the choice
/// lights the real one, then the promise that picking changes the screen.
struct BeatGlowStylePicker: View {
    @Binding var selection: BeatGlowStyle
    /// The cards stop flashing while the window is hidden: a page nobody can
    /// see must not keep four timelines running.
    var paused: Bool = false
    /// With the switch off, the caption promises only what picking does.
    var isEnabled: Bool = true
    /// The colour the current song gives the light, or the hot pink fallback.
    var tint: Color = BeatGlowLook.color

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: 8, alignment: .top),
        count: 4
    )

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Style")
                .font(AppTypography.interface(15, weight: .semibold))

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(BeatGlowStyle.allCases) { style in
                    BeatGlowStyleCard(
                        style: style,
                        selected: selection == style,
                        paused: paused,
                        tint: tint
                    ) {
                        selection = style
                    }
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.primary.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
            )
            .modifier(CheckFrameProbe(name: "beat-glow-styles"))

            Text(isEnabled
                 ? "Pick one to see it flash on your screen. The light takes the album's main colour, or hot pink when the song has no cover."
                 : "Pick a style, then switch it on to see it flash on your screen. The light takes the album's main colour, or hot pink when the song has no cover.")
                .font(AppTypography.interface(11))
                .foregroundStyle(.secondary)
        }
    }
}

private struct BeatGlowStyleCard: View {
    let style: BeatGlowStyle
    let selected: Bool
    let paused: Bool
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                thumbnail
                Text(style.title)
                    .font(AppTypography.interface(12, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(style.subtitle)
                    .font(AppTypography.interface(10))
                    .foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(style.title)
        .accessibilityValue(selected ? "Selected" : "")
        .modifier(CheckFrameProbe(name: "beat-glow-style-\(style.rawValue)"))
    }

    /// The preview flashes on its own clock: a silent room still shows what the
    /// style does, and all four cards land on the same beat.
    private var thumbnail: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: paused)) { context in
            let level = BeatGlowLook.previewLevel(
                at: context.date.timeIntervalSinceReferenceDate
            )
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(white: 0.045))
                BeatGlowPicture(
                    style: style,
                    level: level,
                    notch: style == .rim,
                    color: tint
                )
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        selected ? tint : Color.clear,
                        lineWidth: 2
                    )
                    .padding(-3)
                    .shadow(
                        color: selected ? tint.opacity(0.65) : .clear,
                        radius: 6
                    )
            )
        }
        .frame(height: 82)
        .accessibilityHidden(true)
    }
}
