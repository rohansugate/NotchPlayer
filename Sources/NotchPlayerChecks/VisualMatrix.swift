#if DEBUG
import AppKit
import Foundation
import SwiftUI
@testable import NotchPlayerCore

/// The lyric style visual matrix lives beside SelfTest so the renderer cases,
/// fingerprints and baseline access have one owner instead of swelling the
/// main check file.
extension SelfTest {
    // MARK: - Visual matrix

    /// Every style, surface, theme and content case has to put ink inside its
    /// canvas and keep the same shape as its baseline. The baseline is a coarse
    /// 16×10 ink fingerprint rather than a full screenshot: it is small enough
    /// to keep in source and still notices text moving, crowding, disappearing
    /// or being pushed off the canvas. Stars runs once per font choice, so
    /// Rounded, Serif and Playfair each hold their own bounds and baseline.
    ///
    /// `NP_VISUAL_MATRIX_FILTER` narrows the run to matching keys while
    /// debugging a single style or surface. Failures write their render to
    /// `/tmp/notchplayer-visual-matrix` for inspection.
    @MainActor
    static func checkVisualMatrix() {
        let printing = ProcessInfo.processInfo.environment["NP_PRINT_VISUAL_MATRIX"] == "1"
        let dumping = ProcessInfo.processInfo.environment["NP_VISUAL_MATRIX_DUMP"] == "1"
        let filter = ProcessInfo.processInfo.environment["NP_VISUAL_MATRIX_FILTER"]
        var missing = 0
        var matched = 0
        let allKeys = Set(visualMatrixCases().map(\.key))

        // The two timing cases have to sit on opposite sides of the same line
        // change, or the axis is not testing what its names claim.
        let edgeFrame = LyricTiming.frame(
            at: VisualMatrixContent.edge.time,
            lines: DemoLyrics.lines
        )
        let transitionFrame = LyricTiming.frame(
            at: VisualMatrixContent.transition.time,
            lines: DemoLyrics.lines
        )
        expect(
            "visual matrix: the timing cases straddle a line change",
            edgeFrame.index != transitionFrame.index,
            "edge line \(edgeFrame.index), transition line \(transitionFrame.index)"
        )

        for (style, font) in LyricsStyle.allCases.flatMap({ style in
            visualMatrixFonts(for: style).map { (style, $0) }
        }) {
            for surface in VisualMatrixSurface.allCases {
                for theme in LyricsTheme.allCases {
                    for content in VisualMatrixContent.allCases {
                        let test = VisualMatrixCase(
                            style: style,
                            surface: surface,
                            theme: theme,
                            content: content,
                            starsFont: font
                        )
                        if let filter, !test.key.contains(filter) { continue }
                        matched += 1
                        guard let image = renderVisualMatrix(test) else {
                            fail("visual matrix: \(test.key) did not render")
                            continue
                        }
                        if dumping {
                            _ = dumpVisualMatrix(image, for: test.key)
                        }
                        guard let ink = visualMatrixInk(image) else {
                            fail("visual matrix: \(test.key) drew nothing")
                            continue
                        }
                        // The baseline fingerprint is an ink mask, so a sign
                        // that collapsed to one flat tube colour would still
                        // match. Keep the reference's multiple neon runs under
                        // test on the canonical card.
                        if test.style == .neonTitle,
                           test.surface == .card,
                           test.theme == .black,
                           test.content == .normal {
                            let hues = visualMatrixHueBuckets(image)
                            expect(
                                "visual matrix: Neon Title carries several tube hues",
                                hues >= 2,
                                "\(hues) saturated hue buckets"
                            )
                        }
                        if test.style == .neonTitle, test.content == .long {
                            let frame = LyricTiming.frame(
                                at: test.content.time,
                                lines: test.content.lines
                            )
                            if let layout = LyricsRenderer.neonTitleLayout(
                                frame: frame,
                                size: test.surface.size
                            ) {
                                let contained = layout.sign
                                    .insetBy(dx: -0.5, dy: -0.5)
                                    .contains(layout.ink)
                                expect(
                                    "visual matrix: \(test.key) keeps its title ink inside the sign",
                                    contained,
                                    "ink \(layout.ink) sign \(layout.sign)"
                                )
                            } else {
                                fail("visual matrix: \(test.key) has no neon sign layout")
                            }
                        }
                        let inside = ink.minX >= 1
                            && ink.minY >= 1
                            && ink.maxX <= image.width - 2
                            && ink.maxY <= image.height - 2
                        let boundsPath = inside ? nil : dumpVisualMatrix(image, for: test.key)
                        let boundsDetail = "ink \(ink.minX)...\(ink.maxX) x \(ink.minY)...\(ink.maxY) in \(image.width)x\(image.height)"
                            + (boundsPath.map { "; render \($0)" } ?? "")
                        expect(
                            "visual matrix: \(test.key) stays inside its canvas",
                            inside,
                            boundsDetail
                        )
                        // Long text is the likeliest source of a small clip.
                        // Render one theme of that stage case at full resolution
                        // for the bounds check; layout is theme-independent and
                        // fingerprints stay at half size. Printing mode is for
                        // baseline capture, so it skips this extra pass.
                        if !printing,
                           test.surface == .stage,
                           test.content == .long,
                           test.theme == .black {
                            if let full = renderVisualMatrix(test, scale: 1),
                               let fullInk = visualMatrixInk(full) {
                                let fullInside = fullInk.minX >= 1
                                    && fullInk.minY >= 1
                                    && fullInk.maxX <= full.width - 2
                                    && fullInk.maxY <= full.height - 2
                                let path = fullInside ? nil : dumpVisualMatrix(full, for: test.key)
                                expect(
                                    "visual matrix: \(test.key) stays inside at full resolution",
                                    fullInside,
                                    "ink \(fullInk.minX)...\(fullInk.maxX) x \(fullInk.minY)...\(fullInk.maxY) in \(full.width)x\(full.height)"
                                        + (path.map { "; render \($0)" } ?? "")
                                )
                            } else {
                                fail("visual matrix: \(test.key) did not render at full resolution")
                            }
                        }

                        if printing {
                            print("matrix \(test.key) \(ink.fingerprint)")
                            continue
                        }
                        guard let expected = VisualMatrixBaselines.fingerprints[test.key] else {
                            missing += 1
                            fail("visual matrix: \(test.key) has no baseline")
                            continue
                        }
                        let matches = ink.fingerprint == expected
                        if matches {
                            expect("visual matrix: \(test.key) matches its baseline", true)
                        } else {
                            let path = dumpVisualMatrix(image, for: test.key)
                            expect(
                                "visual matrix: \(test.key) matches its baseline",
                                false,
                                "expected \(expected), got \(ink.fingerprint)"
                                    + (path.map { "; render \($0)" } ?? "")
                            )
                        }
                    }
                }
            }
        }

        if matched == 0 {
            fail("visual matrix: the filter matched no cases")
        }
        if missing > 0 {
            fail("visual matrix: \(missing) cases have no baseline")
        }

        // Printing is baseline capture: the old table is expected to be stale
        // until the script writes the new one, so these checks only run on a
        // normal verification pass.
        if !printing {
            let baselineKeys = Set(VisualMatrixBaselines.fingerprints.keys)
            let stale = baselineKeys.subtracting(allKeys)
            expect(
                "visual matrix: the baseline has no stale entries",
                stale.isEmpty,
                "\(stale.sorted())"
            )
            expect(
                "visual matrix: the baseline covers the whole matrix",
                baselineKeys.count == allKeys.count,
                "\(baselineKeys.count) baselines for \(allKeys.count) cases"
            )

            let identicalBoundaries: [String] = LyricsStyle.allCases.flatMap { style in
                visualMatrixFonts(for: style).flatMap { font in
                    VisualMatrixSurface.allCases.flatMap { surface -> [String] in
                        LyricsTheme.allCases.compactMap { theme -> String? in
                            let edge = VisualMatrixCase(
                                style: style,
                                surface: surface,
                                theme: theme,
                                content: .edge,
                                starsFont: font
                            ).key
                            let transition = VisualMatrixCase(
                                style: style,
                                surface: surface,
                                theme: theme,
                                content: .transition,
                                starsFont: font
                            ).key
                            guard let edgeHash = VisualMatrixBaselines.fingerprints[edge],
                                  let transitionHash = VisualMatrixBaselines.fingerprints[transition]
                            else { return nil }
                            return edgeHash == transitionHash ? "\(edge) / \(transition)" : nil
                        }
                    }
                }
            }
            expect(
                "visual matrix: every line-end and line-start render differs",
                identicalBoundaries.isEmpty,
                "\(identicalBoundaries)"
            )
        }
    }

    @MainActor
    private static func renderVisualMatrix(
        _ test: VisualMatrixCase,
        scale: CGFloat? = nil
    ) -> CGImage? {
        // Use the same look the app resolves, including each style's default
        // accent. Rendering AlbumPalette directly would test an album-blue
        // Neon Title instead of the pink/violet default the app actually uses.
        let palette: FlowersPalette?
        let background: Color
        let colors: AlbumPalette.AlbumColors
        if test.style == .flowers {
            let flowers = FlowersPalette.themeDefault(test.theme)
            palette = flowers
            background = flowers.background
            colors = AlbumPalette.colors(for: nil, theme: test.theme)
        } else {
            let look = LyricsLook(
                style: test.style,
                theme: test.theme,
                backdrop: .noir,
                track: nil
            )
            palette = nil
            background = look.flatBackground
            colors = look.colors
        }
        let lines = test.content.lines
        let time = test.content.time
        let size = test.surface.size
        let starsFont = test.starsFont ?? .rounded
        let view: AnyView

        if test.surface == .card {
            view = AnyView(
                IslandLyricsPage(
                    track: visualMatrixTrack,
                    lines: lines,
                    status: "",
                    style: test.style,
                    theme: test.theme,
                    colors: colors,
                    flowers: palette,
                    starsFont: starsFont,
                    source: .local,
                    position: { _ in time },
                    arcadeBackdrop: AnyShapeStyle(background)
                )
                .frame(width: size.width, height: size.height)
                .background(background)
            )
        } else {
            view = AnyView(
                LyricsCanvas(
                    lines: lines,
                    style: test.style,
                    theme: test.theme,
                    colors: colors,
                    flowers: palette,
                    starsFont: starsFont,
                    position: { _ in time },
                    paused: true,
                    placeholder: "Looking for lyrics…"
                )
                .frame(width: size.width, height: size.height)
                .background(background)
            )
        }

        let renderer = ImageRenderer(content: view)
        renderer.scale = scale ?? test.surface.renderScale
        return renderer.cgImage
    }

    struct VisualMatrixInk {
        let minX: Int
        let minY: Int
        let maxX: Int
        let maxY: Int
        let fingerprint: UInt64
    }

    private enum VisualMatrixSurface: String, CaseIterable {
        case card
        case dashboard
        case stage

        var size: CGSize {
            switch self {
            case .card: CGSize(width: 404, height: 184)
            case .dashboard: CGSize(width: 640, height: 190)
            case .stage: CGSize(width: 1512, height: 982)
            }
        }

        /// The stage layout still uses its full logical size; half-resolution
        /// pixels keep the matrix quick to render and scan. The Dashboard
        /// preview is 640×190 at its real pane width and fixed height.
        var renderScale: CGFloat {
            switch self {
            case .card, .dashboard: 1
            case .stage: 0.5
            }
        }
    }

    private enum VisualMatrixContent: String, CaseIterable {
        case normal
        case rtl
        case long
        case edge
        case transition
        case empty

        var lines: [LyricLine] {
            switch self {
            case .normal:
                return DemoLyrics.lines
            case .rtl:
                return [
                    LyricLine(start: 0, text: "שלום עולם"),
                    LyricLine(start: 3, text: "אני שומע את השיר"),
                    LyricLine(start: 6, text: "הלילה נפתח לרווחה")
                ]
            case .long:
                return [
                    LyricLine(start: 0, text: "hold the light under the notch"),
                    LyricLine(
                        start: 3,
                        text: "the record turns beneath the stars while every word arrives exactly where it belongs and the night keeps opening wider and wider supercalifragilisticexpialidocious"
                    ),
                    LyricLine(start: 9, text: "so play it again")
                ]
            case .edge, .transition:
                return DemoLyrics.lines
            case .empty:
                return []
            }
        }

        var time: Double {
            switch self {
            case .normal: 4.2
            case .rtl: 4.2
            case .long: 8.4
            case .edge: 4.799
            case .transition: 4.8
            case .empty: 0
            }
        }
    }

    private struct VisualMatrixCase {
        let style: LyricsStyle
        let surface: VisualMatrixSurface
        let theme: LyricsTheme
        let content: VisualMatrixContent
        /// The face for a Stars case; nil on every other style, and on Stars
        /// cases that do not name one.
        var starsFont: StarsFont? = nil

        var key: String {
            let base = "\(style.rawValue)|\(surface.rawValue)|\(theme.rawValue)|\(content.rawValue)"
            guard let font = starsFont else { return base }
            return base + "|\(font.rawValue)"
        }
    }

    /// The faces each style draws in. Stars runs every offered face; every
    /// other style keeps its one designed face.
    private static func visualMatrixFonts(for style: LyricsStyle) -> [StarsFont?] {
        style == .stars ? StarsFont.allCases.map { Optional($0) } : [nil]
    }

    /// Every case the matrix records, in the order it walks them.
    private static func visualMatrixCases() -> [VisualMatrixCase] {
        LyricsStyle.allCases.flatMap { style in
            visualMatrixFonts(for: style).flatMap { font in
                VisualMatrixSurface.allCases.flatMap { surface in
                    LyricsTheme.allCases.flatMap { theme in
                        VisualMatrixContent.allCases.map { content in
                            VisualMatrixCase(
                                style: style,
                                surface: surface,
                                theme: theme,
                                content: content,
                                starsFont: font
                            )
                        }
                    }
                }
            }
        }
    }

    /// How many distinct saturated hue buckets the inner sign uses. The ink
    /// fingerprint is deliberately colour-blind, so this keeps a multi-tube
    /// neon palette from collapsing to one hue unnoticed. The frame is outside
    /// the sampled inset: one word colour plus the frame must not pass.
    private static func visualMatrixHueBuckets(_ image: CGImage) -> Int {
        guard image.width > 4, image.height > 4 else { return 0 }
        let bitmap = NSBitmapImageRep(cgImage: image)
        let x0 = Int(CGFloat(image.width) * 0.12)
        let x1 = Int(CGFloat(image.width) * 0.88)
        let y0 = Int(CGFloat(image.height) * 0.2)
        let y1 = Int(CGFloat(image.height) * 0.8)
        var buckets = Set<Int>()
        for y in stride(from: y0, to: y1, by: 2) {
            for x in stride(from: x0, to: x1, by: 2) {
                guard let color = bitmap.colorAt(x: x, y: y)?
                    .usingColorSpace(.sRGB) else { continue }
                var hue: CGFloat = 0
                var saturation: CGFloat = 0
                var brightness: CGFloat = 0
                var alpha: CGFloat = 0
                color.getHue(
                    &hue,
                    saturation: &saturation,
                    brightness: &brightness,
                    alpha: &alpha
                )
                guard saturation > 0.35, brightness > 0.25 else { continue }
                buckets.insert(Int(hue * 12))
            }
        }
        return buckets.count
    }

    /// The ink mask is relative to the solid background sampled at the top-left
    /// corner, so it works for both lyric themes and Flowers papers. The
    /// fingerprint is a 16×10 coverage grid plus an FNV-1a hash.
    static func visualMatrixInk(_ image: CGImage) -> VisualMatrixInk? {
        guard let data = image.dataProvider?.data as Data?, image.width > 2, image.height > 2 else {
            return nil
        }
        let bytesPerPixel = max(image.bitsPerPixel / 8, 1)
        guard image.bytesPerRow >= image.width * bytesPerPixel else { return nil }
        let spare = spareChannel(image, bytesPerPixel: bytesPerPixel)
        let background = (0..<bytesPerPixel).map { data[$0] }
        var mask = [Bool](repeating: false, count: image.width * image.height)
        var minX = image.width
        var minY = image.height
        var maxX = -1
        var maxY = -1

        for y in 0..<image.height {
            for x in 0..<image.width {
                let offset = y * image.bytesPerRow + x * bytesPerPixel
                guard offset + bytesPerPixel <= data.count else { continue }
                for channel in 0..<bytesPerPixel where channel != spare {
                    if abs(Int(data[offset + channel]) - Int(background[channel])) > 18 {
                        mask[y * image.width + x] = true
                        minX = min(minX, x)
                        minY = min(minY, y)
                        maxX = max(maxX, x)
                        maxY = max(maxY, y)
                        break
                    }
                }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }

        let columns = 16
        let rows = 10
        var fingerprint: UInt64 = 0xcbf2_9ce4_8422_2325
        for row in 0..<rows {
            let y0 = image.height * row / rows
            let y1 = image.height * (row + 1) / rows
            for column in 0..<columns {
                let x0 = image.width * column / columns
                let x1 = image.width * (column + 1) / columns
                var ink = 0
                for y in y0..<y1 {
                    for x in x0..<x1 where mask[y * image.width + x] {
                        ink += 1
                    }
                }
                let area = max(1, (x1 - x0) * (y1 - y0))
                let coverage = UInt8(min(255, ink * 255 / area))
                fingerprint = (fingerprint ^ UInt64(coverage)) &* 0x0000_0100_0000_01b3
            }
        }
        return VisualMatrixInk(
            minX: minX,
            minY: minY,
            maxX: maxX,
            maxY: maxY,
            fingerprint: fingerprint
        )
    }

    private static func spareChannel(_ image: CGImage, bytesPerPixel: Int) -> Int? {
        switch image.alphaInfo {
        case .premultipliedFirst, .first, .noneSkipFirst, .alphaOnly:
            return 0
        case .premultipliedLast, .last, .noneSkipLast:
            return bytesPerPixel - 1
        default:
            return nil
        }
    }

    @discardableResult
    private static func dumpVisualMatrix(_ image: CGImage, for key: String) -> String? {
        let directory = URL(fileURLWithPath: "/tmp/notchplayer-visual-matrix", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            guard let data = NSBitmapImageRep(cgImage: image)
                .representation(using: .png, properties: [:]) else { return nil }
            let name = key.replacingOccurrences(of: "|", with: "-") + ".png"
            let url = directory.appendingPathComponent(name)
            try data.write(to: url)
            return url.path
        } catch {
            return nil
        }
    }
}

private let visualMatrixTrack = Track(
    source: .sample,
    title: "Visual Matrix",
    artist: "Notch Player",
    album: "Checks",
    duration: 40,
    position: 0,
    isPlaying: true,
    artwork: nil,
    filePath: nil
)
#endif
