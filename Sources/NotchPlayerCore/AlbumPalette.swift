import AppKit
import SwiftUI

/// Picks a vibrant colour out of the album art and keeps it legible on the
/// lyric background. The colour tints the words from the cover, computed once
/// per track.
@MainActor
enum AlbumPalette {
    private static var cache: [String: NSColor] = [:]
    private static var paperCache: [String: [NSColor]] = [:]
    private static let fallback = NSColor(srgbRed: 0.36, green: 0.63, blue: 0.95, alpha: 1)

    /// The sample's papers, used by the preview and by any cover that cannot
    /// supply a palette of its own.
    private static let samplePapers: [NSColor] = [
        NSColor(srgbRed: 0.93, green: 0.88, blue: 0.76, alpha: 1),
        NSColor(srgbRed: 0.36, green: 0.29, blue: 0.12, alpha: 1),
        NSColor(srgbRed: 0.42, green: 0.16, blue: 0.10, alpha: 1),
        NSColor(srgbRed: 0.98, green: 0.55, blue: 0.38, alpha: 1),
        NSColor(srgbRed: 0.6, green: 0.62, blue: 0.64, alpha: 1)
    ]

    private static func accent(for track: Track?, theme: LyricsTheme) -> Color {
        guard let track else {
            return Color(nsColor: adjusted(fallback, for: theme))
        }

        let base: NSColor
        if let cached = cache[track.id] {
            base = cached
        } else if let artwork = track.artwork, let sampled = dominantColor(from: artwork) {
            cache[track.id] = sampled
            base = sampled
        } else {
            base = fallback
        }
        return Color(nsColor: adjusted(base, for: theme))
    }

    /// The colours one album gives the lyrics: the tint for the moving styles,
    /// the papers for the collage, and the sleeve's own colours for the
    /// Flowers cover match (untouched by the lyric theme).
    struct AlbumColors {
        let accent: Color
        let papers: [Color]
        let cover: [Color]
    }

    static func colors(for track: Track?, theme: LyricsTheme) -> AlbumColors {
        AlbumColors(
            accent: accent(for: track, theme: theme),
            papers: papers(for: track, theme: theme),
            cover: matchColors(for: track)
        )
    }

    private static func adjusted(_ color: NSColor, for theme: LyricsTheme) -> NSColor {
        guard let rgb = color.usingColorSpace(.deviceRGB) else { return color }
        let brightness: CGFloat = theme == .black
            ? max(rgb.brightnessComponent, 0.82)
            : min(rgb.brightnessComponent, 0.55)
        return NSColor(
            hue: rgb.hueComponent,
            saturation: max(rgb.saturationComponent, 0.6),
            brightness: brightness,
            alpha: 1
        )
    }

    /// Averages the most saturated, brightest sixth of a small downsample of the
    /// artwork. Greyscale covers fall back to their average colour.
    nonisolated static func dominantColor(from image: NSImage) -> NSColor? {
        let side = 24
        guard let rep = sampled(image, side: side) else { return nil }

        var samples: [(score: CGFloat, r: CGFloat, g: CGFloat, b: CGFloat)] = []
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var count: CGFloat = 0

        for x in 0..<side {
            for y in 0..<side {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                red += color.redComponent
                green += color.greenComponent
                blue += color.blueComponent
                count += 1

                let saturation = color.saturationComponent
                let brightness = color.brightnessComponent
                guard saturation > 0.12, brightness > 0.12 else { continue }
                samples.append((
                    saturation * (0.3 + brightness),
                    color.redComponent,
                    color.greenComponent,
                    color.blueComponent
                ))
            }
        }

        guard count > 0 else { return nil }

        if samples.isEmpty {
            return NSColor(deviceRed: red / count, green: green / count, blue: blue / count, alpha: 1)
        }

        samples.sort { $0.score > $1.score }
        let top = samples.prefix(max(1, samples.count / 6))
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        for sample in top {
            r += sample.r
            g += sample.g
            b += sample.b
        }
        let n = CGFloat(top.count)
        return NSColor(deviceRed: r / n, green: g / n, blue: b / n, alpha: 1)
    }

    /// The sleeve's own sampled colours: nil without artwork, so a caller that
    /// promises a cover match has nothing to pretend to match.
    private static func coverPapers(for track: Track?) -> [NSColor]? {
        guard let track else { return nil }
        if let cached = paperCache[track.id] { return cached }
        guard let artwork = track.artwork, let sampled = palette(from: artwork) else { return nil }
        paperCache[track.id] = sampled
        return sampled
    }

    /// The sleeve's colours for the Flowers cover match, and only those: the
    /// sample papers are the preview's fallback, not an album the user chose.
    /// A sleeve with too little colour for the paper sampler (a solid black
    /// cover, say) still has a dominant colour, so it still matches.
    private static func matchColors(for track: Track?) -> [Color] {
        guard let track else { return [] }
        if let papers = coverPapers(for: track) {
            return papers.map { Color(nsColor: $0) }
        }
        guard let artwork = track.artwork, let dominant = dominantColor(from: artwork) else {
            return []
        }
        return [Color(nsColor: dominant)]
    }

    /// The Collage papers for a track: colours taken from its cover, or the
    /// sample's own set while there is no artwork yet. On white the lightest
    /// paper gains a little colour so it does not vanish into the background.
    private static func papers(for track: Track?, theme: LyricsTheme) -> [Color] {
        let base = coverPapers(for: track) ?? samplePapers

        return base.map { color in
            guard theme == .white, let rgb = color.usingColorSpace(.deviceRGB) else {
                return Color(nsColor: color)
            }
            guard rgb.brightnessComponent > 0.8 else { return Color(nsColor: rgb) }
            return Color(nsColor: NSColor(
                hue: rgb.hueComponent,
                saturation: max(rgb.saturationComponent, 0.12),
                brightness: 0.84,
                alpha: 1
            ))
        }
    }

    /// The cover's own colours for the Collage style: a light paper, the most
    /// common tones and a dark paper, so the slips are cut from the album.
    nonisolated static func palette(from image: NSImage) -> [NSColor]? {
        let side = 32
        guard let rep = sampled(image, side: side) else { return nil }

        var buckets: [Int: (count: CGFloat, red: CGFloat, green: CGFloat, blue: CGFloat, score: CGFloat)] = [:]
        var light: (score: CGFloat, color: NSColor)?
        var dark: (score: CGFloat, color: NSColor)?

        for x in 0..<side {
            for y in 0..<side {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                let brightness = color.brightnessComponent
                let saturation = color.saturationComponent
                let hue = color.hueComponent

                if brightness > 0.6 {
                    let score = brightness - saturation * 0.5
                    if score > (light?.score ?? 0) { light = (score, color) }
                }
                if brightness < 0.45 {
                    let score = 1 - brightness - saturation * 0.3
                    if score > (dark?.score ?? 0) { dark = (score, color) }
                }

                guard brightness > 0.06 else { continue }
                let bucket = min(11, Int(hue * 12))
                var entry = buckets[bucket] ?? (0, 0, 0, 0, 0)
                entry.count += 1
                entry.red += color.redComponent
                entry.green += color.greenComponent
                entry.blue += color.blueComponent
                entry.score += (0.3 + saturation) * (0.35 + brightness)
                buckets[bucket] = entry
            }
        }

        var papers: [NSColor] = []
        if let light {
            papers.append(NSColor(
                hue: light.color.hueComponent,
                saturation: min(light.color.saturationComponent * 0.6, 0.2),
                brightness: max(light.color.brightnessComponent, 0.9),
                alpha: 1
            ))
        }

        let ranked = buckets.values
            .map { entry -> (score: CGFloat, color: NSColor) in
                let count = max(entry.count, 1)
                return (
                    entry.score / count,
                    NSColor(
                        deviceRed: entry.red / count,
                        green: entry.green / count,
                        blue: entry.blue / count,
                        alpha: 1
                    )
                )
            }
            .sorted { $0.score > $1.score }

        for entry in ranked.prefix(4) where !papers.contains(where: { similar($0, entry.color) }) {
            papers.append(entry.color)
        }

        if let dark {
            let paper = NSColor(
                hue: dark.color.hueComponent,
                saturation: min(dark.color.saturationComponent, 0.35),
                brightness: min(dark.color.brightnessComponent, 0.22),
                alpha: 1
            )
            if !papers.contains(where: { similar($0, paper) }) {
                papers.append(paper)
            }
        }

        return papers.count >= 2 ? papers : nil
    }

    /// Draws the artwork into a small bitmap so its colours can be counted.
    private nonisolated static func sampled(_ image: NSImage, side: Int) -> NSBitmapImageRep? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: side,
            pixelsHigh: side,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return nil }

        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        guard let graphics = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.current = graphics
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side), from: .zero, operation: .copy, fraction: 1)
        return rep
    }

    private nonisolated static func similar(_ a: NSColor, _ b: NSColor) -> Bool {
        let red = a.redComponent - b.redComponent
        let green = a.greenComponent - b.greenComponent
        let blue = a.blueComponent - b.blueComponent
        return (red * red + green * green + blue * blue).squareRoot() < 0.1
    }
}
