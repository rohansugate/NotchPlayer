import AppKit
import SwiftUI

/// The resolved colours for the Dashboard window. Gray is the system window,
/// black and white are fixed, and album is a muted wash of the current cover.
struct DashboardAppearance {
    let scheme: ColorScheme
    let backgroundNS: NSColor
    let sidebarNS: NSColor
    let appearanceName: NSAppearance.Name?

    /// Gray leaves AppKit's own appearance alone; every other choice names one.
    var isCustom: Bool { appearanceName != nil }
    var background: Color { Color(nsColor: backgroundNS) }
    var sidebar: Color { Color(nsColor: sidebarNS) }
    var windowBackground: NSColor { backgroundNS }

    /// Labels on the Dashboard's own surface follow that surface, not the
    /// inherited button scheme: an album wash can be light while the system
    /// appearance is dark, and the style cards still need to stay readable.
    var cardForeground: Color {
        guard let rgb = backgroundNS.usingColorSpace(.sRGB) else {
            return scheme == .dark ? .white : .black
        }
        let luminance = 0.2126 * rgb.redComponent
            + 0.7152 * rgb.greenComponent
            + 0.0722 * rgb.blueComponent
        return luminance > 0.55 ? .black : .white
    }

    /// The player republishes its track every poll. Keep one sampled cover,
    /// with its artwork retained, so a status-only poll does not resample and
    /// a reused image address cannot produce a stale colour.
    @MainActor
    private static var coverColor: (trackID: String, artwork: NSImage, color: NSColor)?

    /// Resolves the chosen colour against the current cover. Album without
    /// artwork falls back to Gray rather than inventing a colour.
    @MainActor
    static func resolve(
        choice: DashboardColor,
        track: Track?,
        systemScheme: ColorScheme
    ) -> DashboardAppearance {
        switch choice {
        case .gray:
            return system(systemScheme)
        case .black:
            return solid(
                background: NSColor(white: 0.075, alpha: 1),
                sidebar: NSColor(white: 0.115, alpha: 1),
                scheme: .dark
            )
        case .white:
            return solid(
                background: NSColor(white: 0.985, alpha: 1),
                sidebar: NSColor(white: 0.955, alpha: 1),
                scheme: .light
            )
        case .album:
            guard let color = albumColor(for: track) else {
                return system(systemScheme)
            }
            return album(color)
        }
    }

    /// The swatch for the Album choice, or nil while there is no cover to take
    /// a colour from.
    @MainActor
    static func albumSwatch(for track: Track?) -> Color? {
        guard let color = albumColor(for: track) else { return nil }
        return Color(nsColor: color)
    }

    @MainActor
    private static func albumColor(for track: Track?) -> NSColor? {
        guard let track, let artwork = track.artwork else { return nil }
        if let cached = coverColor, cached.trackID == track.id, cached.artwork === artwork {
            return cached.color
        }
        guard let color = AlbumPalette.dominantColor(from: artwork)?.usingColorSpace(.deviceRGB) else {
            return nil
        }
        coverColor = (track.id, artwork, color)
        return color
    }

    private static func system(_ scheme: ColorScheme) -> DashboardAppearance {
        DashboardAppearance(
            scheme: scheme,
            backgroundNS: .windowBackgroundColor,
            sidebarNS: .windowBackgroundColor,
            appearanceName: nil
        )
    }

    private static func solid(
        background: NSColor,
        sidebar: NSColor,
        scheme: ColorScheme
    ) -> DashboardAppearance {
        DashboardAppearance(
            scheme: scheme,
            backgroundNS: background,
            sidebarNS: sidebar,
            appearanceName: scheme == .dark ? .darkAqua : .aqua
        )
    }

    /// Keeps the cover's hue but lowers it to a window wash: a dark cover
    /// gives a dark Dashboard, a bright one a pale Dashboard. The sidebar is a
    /// shade away from the detail so the split still reads.
    private static func album(_ color: NSColor) -> DashboardAppearance {
        let light = luminance(of: color) > 0.58
        let hue = color.hueComponent
        let saturation = color.saturationComponent
        let background = light
            ? NSColor(hue: hue, saturation: min(saturation * 0.45, 0.20), brightness: 0.965, alpha: 1)
            : NSColor(hue: hue, saturation: min(saturation * 0.65, 0.42), brightness: 0.135, alpha: 1)
        let sidebar = light
            ? NSColor(hue: hue, saturation: min(saturation * 0.5, 0.24), brightness: 0.925, alpha: 1)
            : NSColor(hue: hue, saturation: min(saturation * 0.7, 0.48), brightness: 0.19, alpha: 1)
        return DashboardAppearance(
            scheme: light ? .light : .dark,
            backgroundNS: background,
            sidebarNS: sidebar,
            appearanceName: light ? .aqua : .darkAqua
        )
    }

    /// Perceived brightness, so a saturated red cover stays dark while a
    /// yellow one becomes a pale window.
    private static func luminance(of color: NSColor) -> CGFloat {
        guard let rgb = color.usingColorSpace(.deviceRGB) else { return 0.5 }
        return 0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.0722 * rgb.blueComponent
    }
}