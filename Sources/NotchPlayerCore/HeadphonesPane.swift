import SwiftUI

/// The Headphones page: show headphones in the island for a moment when they
/// connect, and pick how they show in the open player while music plays in
/// them.
struct HeadphonesPane: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var headphones: HeadphonesMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PaneTitle(title: "Headphones", subtitle: "When They Connect")

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Show in the Island")
                            .font(AppTypography.interface(16, weight: .semibold))
                        Text("They turn for a moment, with their battery.")
                            .font(AppTypography.interface(11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    Toggle("", isOn: $settings.headphonesMoment)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .accessibilityLabel("Show in the Island")
                        .accessibilityHint("Shows your headphones in the island for a moment when they connect.")
                        .modifier(CheckFrameProbe(name: "headphone-moment-toggle"))
                }
                .padding(18)

                Divider().padding(.horizontal, 18)

                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Text("In the Player")
                            .font(AppTypography.interface(11, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(settings.headphonePlayerStyle.title)
                            .font(AppTypography.interface(10))
                            .foregroundStyle(.tertiary)
                    }

                    HStack(spacing: 12) {
                        ForEach(HeadphonePlayerStyle.allCases) { style in
                            let selected = settings.headphonePlayerStyle == style
                            Button {
                                settings.headphonePlayerStyle = style
                            } label: {
                                SelectableCard(selected: selected) {
                                    HStack(spacing: 12) {
                                        HeadphonesArt(
                                            turning: style == .turning && settings.dashboardVisible,
                                            size: 34
                                        )
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(style.title)
                                                .font(AppTypography.interface(13, weight: .semibold))
                                            Text(style.detail)
                                                .font(AppTypography.interface(11))
                                                .foregroundStyle(.secondary)
                                                .multilineTextAlignment(.leading)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(style.title)
                            .accessibilityValue(selected ? "Selected" : "")
                            .modifier(CheckFrameProbe(name: "headphone-player-\(style.rawValue)"))
                        }
                    }

                    Text("How your headphones show in the open player while music plays in them.")
                        .font(AppTypography.interface(11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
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

            statusRow
                .modifier(CheckFrameProbe(name: "headphone-status"))

            Text("Notch Player reads the Mac's sound output to find headphones. Battery comes from Bluetooth and never leaves this Mac.")
                .font(AppTypography.interface(11))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .modifier(CheckFrameProbe(name: "headphones-pane"))
    }

    private var statusRow: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: headphones.device == nil ? "headphones" : "checkmark.circle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(headphones.device == nil ? Color.secondary : Color.green)
                .frame(width: 14, height: 14)
            VStack(alignment: .leading, spacing: 2) {
                Text(headphones.device?.name ?? "No headphones connected")
                    .font(AppTypography.interface(11, weight: .medium))
                Text(
                    headphones.device?.statusText
                        ?? "Connect Bluetooth headphones or plug in a pair. The island shows them when they connect."
                )
                .font(AppTypography.interface(10))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
