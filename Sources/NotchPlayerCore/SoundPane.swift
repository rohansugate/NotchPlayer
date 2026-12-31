import AppKit
import SwiftUI

/// The Sound page: one card that turns the equalizer on, five bands that can
/// be dragged, the presets above them, and a preamp for headroom. The controls
/// are live while the equalizer is off; they simply wait for the switch.
struct SoundPane: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var sound: SoundEqualizer

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PaneTitle(
                title: "Sound",
                subtitle: "Five bands for Music, Spotify and Amazon Music"
            )

            equalizerCard

            Text("Drag a band up to hear more of it, down for less. A double-click puts it back to 0.")
                .font(AppTypography.interface(11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Text("An equalizer turns some pitches up and others down. Sub is \(EqualizerBand.sub.detail), Low \(EqualizerBand.low.detail), Mid \(EqualizerBand.mid.detail), Presence \(EqualizerBand.presence.detail), and Air \(EqualizerBand.air.detail). It shapes Music, Spotify and Amazon Music; macOS asks once to let Notch Player hear them. The audio is filtered in memory and never recorded.")
                .font(AppTypography.interface(11))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { sound.activate() }
    }

    private var equalizerCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Equalizer")
                        .font(AppTypography.interface(16, weight: .semibold))
                    Text("Shape how your music sounds")
                        .font(AppTypography.interface(11))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                Toggle("", isOn: $settings.equalizerEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .accessibilityLabel("Equalizer")
                    .accessibilityHint("Lets Notch Player hear Music, Spotify and Amazon Music so it can shape the sound.")
            }
            .padding(18)

            if settings.equalizerEnabled {
                Divider().padding(.horizontal, 18)
                statusRow
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
            }

            Divider().padding(.horizontal, 18)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text("Bands")
                        .font(AppTypography.interface(11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(settings.equalizerPreset?.title ?? "Custom")
                        .font(AppTypography.interface(10))
                        .foregroundStyle(.tertiary)
                }

                HStack(alignment: .top, spacing: 2) {
                    ForEach(EqualizerBand.allCases) { band in
                        EqualizerBandControl(
                            band: band,
                            gain: Binding(
                                get: { settings.equalizerBands[band.rawValue] },
                                set: { settings.setEqualizerGain($0, for: band) }
                            )
                        )
                        .frame(maxWidth: .infinity)
                    }
                }

                HStack(spacing: 6) {
                    ForEach(EqualizerPreset.allCases) { preset in
                        EqualizerPresetButton(
                            preset: preset,
                            selected: settings.equalizerPreset == preset
                        ) {
                            settings.applyEqualizerPreset(preset)
                        }
                    }
                }

                Divider()

                preampRow
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 18)
        }
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.primary.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var statusRow: some View {
        switch sound.status {
        case .off, .starting:
            statusLine(
                symbol: "waveform",
                tint: .secondary,
                title: "Connecting to Music, Spotify or Amazon Music…",
                detail: "The player can take a moment to make its audio available."
            )

        case .waiting:
            VStack(alignment: .leading, spacing: 8) {
                statusLine(
                    symbol: "clock",
                    tint: .orange,
                    title: "Waiting for Music, Spotify or Amazon Music",
                    detail: "Open a player and start a song; the equalizer picks it up."
                )
                Button("Try Again") { sound.retry() }
                    .padding(.leading, 21)
            }

        case .running(let apps):
            statusLine(
                symbol: "waveform",
                tint: .green,
                title: "Active on \(apps)",
                detail: "The menu bar's purple audio dot means macOS is letting Notch Player hear it."
            )

        case .noAudioPermission:
            VStack(alignment: .leading, spacing: 8) {
                statusLine(
                    symbol: "exclamationmark.triangle.fill",
                    tint: .orange,
                    title: "No audio yet",
                    detail: "If a song is playing, allow System Audio Recording for Notch Player in System Settings, then try again."
                )
                HStack(spacing: 8) {
                    Button("Open System Settings…") { openAudioPrivacySettings() }
                    Button("Try Again") { sound.retry() }
                }
                .padding(.leading, 21)
            }

        case .failed(let message):
            VStack(alignment: .leading, spacing: 8) {
                statusLine(
                    symbol: "exclamationmark.triangle.fill",
                    tint: .red,
                    title: "The equalizer isn't running",
                    detail: message
                )
                Button("Try Again") { sound.retry() }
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

    private var preampRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 12) {
                Text("Preamp")
                    .font(AppTypography.interface(11, weight: .medium))
                    .frame(width: 50, alignment: .leading)

                Slider(
                    value: Binding(
                        get: { settings.equalizerPreamp },
                        set: { settings.equalizerPreamp = $0 }
                    ),
                    in: -12...0,
                    step: 0.5
                )
                .controlSize(.small)
                .accessibilityLabel("Preamp")
                .accessibilityValue(preampText)

                Text(preampText)
                    .font(AppTypography.interface(10))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 54, alignment: .trailing)

                Button("Reset") { settings.resetEqualizer() }
                    .disabled(
                        settings.equalizerBands.allSatisfy { $0 == 0 }
                            && settings.equalizerPreamp == 0
                    )
            }

            Text("Preamp lowers the whole signal to leave headroom for boosted bands.")
                .font(AppTypography.interface(10))
                .foregroundStyle(.tertiary)
                .padding(.leading, 62)
        }
    }

    private var preampText: String {
        settings.equalizerPreamp == 0
            ? "0.0 dB"
            : String(format: "%.1f dB", settings.equalizerPreamp)
    }

    private func openAudioPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}

private struct EqualizerPresetButton: View {
    let preset: EqualizerPreset
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(preset.title)
                .font(AppTypography.interface(11, weight: selected ? .medium : .regular))
                .foregroundStyle(selected ? Color.primary : Color.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill(selected ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.05))
                )
                .overlay(
                    Capsule().strokeBorder(
                        selected ? Color.accentColor.opacity(0.85) : Color.primary.opacity(0.08),
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(preset.title) preset")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct EqualizerBandControl: View {
    let band: EqualizerBand
    @Binding var gain: Double
    @FocusState private var focused: Bool

    private let trackHeight: CGFloat = 168
    private let knobSize: CGFloat = 25

    var body: some View {
        VStack(spacing: 5) {
            GeometryReader { geometry in
                let height = geometry.size.height
                let usable = max(height - knobSize, 1)
                let progress = (12 - gain) / 24
                let knobY = knobSize / 2 + CGFloat(progress) * usable
                let trackWidth = min(38, max(28, geometry.size.width * 0.44))

                ZStack {
                    Capsule()
                        .fill(Color.primary.opacity(0.07))
                        .frame(width: trackWidth, height: height)

                    Rectangle()
                        .fill(Color.primary.opacity(0.16))
                        .frame(width: trackWidth - 12, height: 1)

                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(Color.accentColor.opacity(0.7))
                        .frame(width: 3, height: abs(knobY - height / 2))
                        .position(x: geometry.size.width / 2, y: (knobY + height / 2) / 2)

                    Circle()
                        .fill(Color.primary.opacity(0.78))
                        .frame(width: knobSize, height: knobSize)
                        .overlay(
                            Rectangle()
                                .fill(Color(nsColor: .windowBackgroundColor).opacity(0.7))
                                .frame(width: 9, height: 1.5)
                        )
                        .shadow(color: .black.opacity(0.22), radius: 3, y: 1)
                        .position(x: geometry.size.width / 2, y: knobY)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            updateGain(at: value.location.y, height: height)
                        }
                )
                .simultaneousGesture(
                    TapGesture(count: 2).onEnded {
                        gain = 0
                    }
                )
            }
            .frame(height: trackHeight)

            Text(gainText)
                .font(AppTypography.interface(10))
                .monospacedDigit()
                .foregroundStyle(gain == 0 ? Color.secondary : Color.primary)

            Text(band.title)
                .font(AppTypography.interface(11, weight: .medium))

            Text(band.frequencyLabel)
                .font(AppTypography.interface(9))
                .foregroundStyle(.tertiary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(band.title)
        .accessibilityValue("\(gainText) decibels")
        .accessibilityHint("Drag up or down to change the band. Double-click to put it back to zero.")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                adjust(by: 1)
            case .decrement:
                adjust(by: -1)
            @unknown default:
                break
            }
        }
        .accessibilityAction(named: "Reset") { gain = 0 }
        .focusable()
        .focused($focused)
        .onKeyPress(.upArrow) {
            adjust(by: 1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            adjust(by: -1)
            return .handled
        }
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(focused ? Color.accentColor : .clear, lineWidth: 2)
                .padding(-4)
        )
        .help("\(band.title): \(gainText) dB at \(band.frequencyLabel). Double-click to reset.")
    }

    private var gainText: String {
        gain == 0 ? "0.0" : String(format: "%+.1f", gain)
    }

    private func updateGain(at y: CGFloat, height: CGFloat) {
        let usable = max(height - knobSize, 1)
        let fraction = min(max((y - knobSize / 2) / usable, 0), 1)
        let raw = 12 - Double(fraction) * 24
        gain = (raw * 2).rounded() / 2
    }

    private func adjust(by amount: Double) {
        gain = min(12, max(-12, gain + amount))
    }
}