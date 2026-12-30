import SwiftUI

/// The Wallpapers page: Off, eleven public-domain paintings and four Unsplash
/// photos, plus a choice for the current album, vinyl record or CD over the
/// wallpaper. Picking one changes the desktop behind the Dashboard at once.
struct WallpapersPane: View {
    @ObservedObject var settings: AppSettings
    let wallpaper: WallpaperController

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: 8, alignment: .top),
        count: 4
    )

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PaneTitle(title: "Wallpapers", subtitle: "A painting or photo behind your desktop")

            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(WallpaperChoice.allCases) { choice in
                    WallpaperCard(
                        choice: choice,
                        selected: settings.wallpaper == choice
                    ) {
                        settings.wallpaper = choice
                    }
                }
            }

            // Keep room for the longest credit, so picking a picture does not
            // move the player choices below it.
            Text(settings.wallpaper.credit ?? "Your own desktop picture shows behind the icons.")
                .font(AppTypography.interface(10))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 26, alignment: .topLeading)
                .modifier(CheckFrameProbe(name: "wallpaper-credit"))

            WallpaperOverlayPicker(settings: settings)

            Text("Wallpapers sit above your desktop picture and below your icons, windows and lyrics. They ignore clicks. Choose Off to go back to your own desktop.")
                .font(AppTypography.interface(11))
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .modifier(CheckFrameProbe(name: "wallpapers-pane"))
        .onAppear { wallpaper.start() }
    }
}

private struct WallpaperCard: View {
    let choice: WallpaperChoice
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SelectableCard(selected: selected) {
                VStack(alignment: .leading, spacing: 4) {
                    preview
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                    // Two lines keep the long titles whole and every card the
                    // same height.
                    Text(choice.title)
                        .font(AppTypography.interface(11, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(2, reservesSpace: true)
                        .minimumScaleFactor(0.8)

                    Text(choice.cardCredit ?? "Your own desktop")
                        .font(AppTypography.interface(9))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choice.title)
        .accessibilityValue(selected ? "Selected" : "")
        .modifier(CheckFrameProbe(name: "wallpaper-\(choice.rawValue)"))
    }

    @ViewBuilder
    private var preview: some View {
        if let image = WallpaperLibrary.image(for: choice) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            ZStack {
                Color.primary.opacity(0.06)
                Image(systemName: "desktopcomputer")
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// The player over the wallpaper: Off, Album, Vinyl or CD.
private struct WallpaperOverlayPicker: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Now Playing")
                .font(AppTypography.interface(11, weight: .medium))
                .foregroundStyle(.secondary)

            HStack(spacing: 6) {
                ForEach(WallpaperOverlay.allCases) { choice in
                    let selected = settings.wallpaperOverlay == choice
                    Button {
                        settings.wallpaperOverlay = choice
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: choice.symbol)
                                .font(.system(size: 11, weight: .medium))
                                .frame(width: 14)
                            Text(choice.title)
                                .font(AppTypography.interface(10, weight: .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(selected ? Color.accentColor : Color.primary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(
                                    selected
                                        ? Color.accentColor.opacity(0.16)
                                        : Color.primary.opacity(0.06)
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(
                                    selected ? Color.accentColor : Color.primary.opacity(0.12),
                                    lineWidth: selected ? 1.5 : 1
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .help(choice.detail)
                    .accessibilityLabel(choice.detail)
                    .accessibilityValue(selected ? "Selected" : "")
                    .modifier(CheckFrameProbe(name: "wallpaper-overlay-\(choice.rawValue)"))
                }
            }

            Text(overlayCaption)
                .font(AppTypography.interface(10))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .modifier(CheckFrameProbe(name: "wallpaper-overlay"))
    }

    private var overlayCaption: String {
        if settings.wallpaper == .off && settings.wallpaperOverlay != .off {
            return "Pick a wallpaper above to show it on the desktop."
        }
        switch settings.wallpaperOverlay {
        case .off: return "Off shows only the wallpaper."
        case .album: return "The album cover sits over the wallpaper while music plays."
        case .vinyl: return "A vinyl record spins over the wallpaper while music plays."
        case .cd: return "A CD spins over the wallpaper while music plays."
        }
    }
}
