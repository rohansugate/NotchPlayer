import AppKit
import CoreText
import SwiftUI

extension LyricsRenderer {
    // MARK: - Neon Title

    /// The current line as a marquee title: every word sits in its finished
    /// place, so the title never jumps as the song reaches it. The revealed
    /// words are drawn in the accent colour under one broad bloom, with the
    /// sung word carrying a second, hotter glow. Unrevealed words reserve
    /// their space but stay dark, like a sign waking up word by word.
    static func drawNeonTitle(
        _ frame: LyricFrame,
        accent: Color,
        theme: LyricsTheme,
        size: CGSize,
        in context: inout GraphicsContext
    ) {
        let words = frame.words
        let revealed = frame.revealedWordCount
        guard revealed > 0 else { return }

        let compact = size.width < compactWidth
        // A neon sign on a white wall sits on a dark board. Black already is
        // that board, so only the white theme draws one.
        let panel = theme == .white
        let signAccent = panel ? neonAccent(accent) : accent
        let wordCompanion = neonHue(
            signAccent,
            shift: -0.10,
            saturationFloor: 0.72,
            brightnessFloor: 0.9
        ) ?? signAccent
        let frameAccent = neonHue(
            signAccent,
            shift: 0.12,
            saturationFloor: 0.72,
            brightnessFloor: 0.9
        ) ?? signAccent
        let palette = NeonPalette(
            primary: signAccent,
            secondary: wordCompanion,
            frame: frameAccent
        )
        guard let layout = neonTitleLayout(frame: frame, size: size) else { return }
        let active = min(frame.activeWord, revealed - 1)
        let font = layout.font

        if !layout.sign.isNull, !layout.sign.isEmpty {
            drawNeonFrame(
                &context,
                sign: layout.sign,
                compact: compact,
                panel: panel,
                accent: palette.frame
            )
        }

        var cores: [Int: GraphicsContext.ResolvedText] = [:]
        var halos: [Int: GraphicsContext.ResolvedText] = [:]
        var fallback: [Int: (path: Path, tube: CGFloat)] = [:]
        for place in layout.places {
            let point = place.point
            let word = words[place.index].uppercased()
            let wordFont = neonWordFont(word, at: font)
            let lit = place.index < revealed
            let singing = lit && place.index == active
            let tube = palette.word(place.index)

            if wordFont.isNeon {
                let text = Text(word).font(AppTypography.neon(font))
                // The sung word gets a white hot core; the rest of the
                // line alternates two tube runs. Words still to come are
                // unlit tubes: faint, but they hold the title's shape.
                cores[place.index] = context.resolve(
                    text.foregroundStyle(
                        singing
                            ? .white
                            : tube.opacity(lit ? 0.9 : 0.18)
                    )
                )
                if lit {
                    halos[place.index] = context.resolve(
                        text.foregroundStyle(tube)
                    )
                }
            } else {
                // Monoton has no Hebrew/Cyrillic coverage. Stroke the
                // system glyph outlines at the same size so a fallback word
                // is still a tube rather than solid type.
                fallback[place.index] = (
                    neonFallbackPath(word, font: wordFont.font, center: point),
                    max(1, font * 0.055)
                )
            }
        }

        // One bloom for the whole lit title, then a tighter halo on the word
        // being sung, so the neon has both a wash and a hot centre.
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: compact ? 4 : 12))
            layer.opacity = 0.42
            for place in layout.places where place.index < revealed {
                if let text = halos[place.index] {
                    layer.draw(text, at: place.point, anchor: .center)
                } else if let tube = fallback[place.index] {
                    layer.stroke(
                        tube.path,
                        with: .color(palette.word(place.index)),
                        lineWidth: tube.tube * 1.15
                    )
                }
            }
        }
        if let hot = layout.places.first(where: { $0.index == active }) {
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: compact ? 2.5 : 7))
                layer.opacity = 0.62
                if let text = halos[active] {
                    layer.draw(text, at: hot.point, anchor: .center)
                } else if let tube = fallback[active] {
                    layer.stroke(
                        tube.path,
                        with: .color(palette.word(active)),
                        lineWidth: tube.tube * 1.25
                    )
                }
            }
        }
        for place in layout.places {
            if let text = cores[place.index] {
                context.draw(text, at: place.point, anchor: .center)
            } else if let tube = fallback[place.index] {
                let color = place.index == active
                    ? Color.white
                    : palette.word(place.index).opacity(
                        place.index < revealed ? 0.9 : 0.18
                    )
                context.stroke(
                    tube.path,
                    with: .color(color),
                    lineWidth: tube.tube
                )
            }
        }
    }

    /// The sign's geometry and the exact glyph ink it has to contain. The
    /// frame is measured from resolved word bounds rather than a nominal line
    /// box: Monoton's line is taller than its cap height, and sizing the sign
    /// from a nominal height let the lowest row and its bloom touch the tube.
    struct NeonTitleLayout {
        let words: [String]
        let font: CGFloat
        let places: [(index: Int, point: CGPoint)]
        let sign: CGRect
        let ink: CGRect
    }

    static func neonTitleLayout(
        frame: LyricFrame,
        size: CGSize
    ) -> NeonTitleLayout? {
        let words = frame.words
        guard !words.isEmpty, frame.revealedWordCount > 0 else { return nil }

        let compact = size.width < compactWidth
        let maxWidth = size.width * (compact ? 0.84 : 0.9)
        let maxHeight = size.height * (compact ? 0.58 : 0.54)
        let font = fittedFont(
            words: words,
            maxWidth: maxWidth,
            maxHeight: maxHeight,
            ceiling: compact
                ? min(maxWidth / 3.4, maxHeight / 1.25)
                : min(maxWidth / 6.8, maxHeight / 2.3),
            floor: compact ? 9 : 15,
            lineHeight: 1.1,
            spacing: { $0 * 0.28 },
            width: neonTitleWidth
        )
        let spacing = font * 0.28
        let widths = words.map { neonTitleWidth($0, at: font) }
        let rows = rowBreaks(widths: widths, maxWidth: maxWidth, spacing: spacing)
        let rowHeight = font * 1.1
        let startY = size.height * (compact ? 0.55 : 0.5)
            - CGFloat(rows.count - 1) * rowHeight / 2
        let rightToLeft = LyricScript.direction(of: frame.line?.text ?? "") == .rightToLeft

        var places: [(index: Int, point: CGPoint)] = []
        var ink = CGRect.null
        for (rowIndex, row) in rows.enumerated() {
            for place in rowPlacement(
                row,
                widths: widths,
                spacing: spacing,
                centreX: size.width / 2,
                rightToLeft: rightToLeft
            ) {
                let point = CGPoint(
                    x: place.x,
                    y: startY + CGFloat(rowIndex) * rowHeight
                )
                places.append((place.index, point))
                ink = ink.union(neonWordInkRect(
                    words[place.index],
                    at: font,
                    centre: point
                ))
            }
        }
        guard !ink.isNull, ink.height > 0 else { return nil }

        let rowTotals = rows.map { row in
            row.reduce(CGFloat(0)) { $0 + widths[$1] }
                + spacing * CGFloat(max(row.count - 1, 0))
        }
        let contentWidth = rowTotals.max() ?? maxWidth
        let padX = max(14, min(font * 0.65, 70))
        // Leave room for the tube bloom on top of the glyph ink itself.
        let padY = max(12, min(font * 0.35, 40)) + (compact ? 6 : 16)
        let signRect = CGRect(
            x: size.width / 2 - contentWidth / 2 - padX,
            y: ink.minY - padY,
            width: contentWidth + padX * 2,
            height: ink.height + padY * 2
        )
        let sign = signRect.intersection(
            CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4)
        )
        guard !sign.isNull, !sign.isEmpty else { return nil }
        return NeonTitleLayout(
            words: words,
            font: font,
            places: places,
            sign: sign,
            ink: ink
        )
    }

    /// The rendered ink of one word around the point SwiftUI centres it on.
    private static func neonWordInkRect(
        _ word: String,
        at size: CGFloat,
        centre: CGPoint
    ) -> CGRect {
        let word = word.uppercased()
        let wordFont = neonWordFont(word, at: size)
        if wordFont.isNeon {
            let line = CTLineCreateWithAttributedString(
                NSAttributedString(
                    string: word,
                    attributes: [.font: wordFont.font]
                )
            )
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            let width = CGFloat(CTLineGetTypographicBounds(
                line,
                &ascent,
                &descent,
                &leading
            ))
            let bounds = CTLineGetBoundsWithOptions(
                line,
                [.useGlyphPathBounds]
            )
            let layoutHeight = ascent + descent + leading
            let baseline = centre.y - layoutHeight / 2 + ascent
            return CGRect(
                x: centre.x - width / 2 + bounds.minX,
                y: baseline - bounds.maxY,
                width: bounds.width,
                height: bounds.height
            )
        }

        return neonFallbackPath(
            word,
            font: wordFont.font,
            center: centre
        ).boundingRect
    }

    /// The board and its two-pass tube: a soft bloom behind a crisp line.
    private static func drawNeonFrame(
        _ context: inout GraphicsContext,
        sign: CGRect,
        compact: Bool,
        panel: Bool,
        accent: Color
    ) {
        let board = Path(
            roundedRect: sign,
            cornerRadius: compact ? 10 : 24
        )
        // A full-width stage sign would otherwise put half of the frame stroke
        // outside the canvas and lose it against the screen edge.
        let inset: CGFloat = compact ? 1.5 : 3
        let frame = Path(
            roundedRect: sign.insetBy(dx: inset, dy: inset),
            cornerRadius: compact ? 9 : 21
        )
        if panel {
            context.fill(board, with: .color(.black.opacity(0.94)))
        }
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: compact ? 2 : 5))
            layer.opacity = 0.36
            layer.stroke(
                frame,
                with: .color(accent),
                lineWidth: compact ? 1.5 : 2.5
            )
        }
        context.stroke(
            frame,
            with: .color(accent.opacity(0.68)),
            lineWidth: compact ? 1 : 1.5
        )
    }

    private static func neonTitleWidth(_ word: String, at size: CGFloat) -> CGFloat {
        let font = neonWordFont(word, at: size).font
        return (word.uppercased() as NSString)
            .size(withAttributes: [.font: font])
            .width
    }

    /// The Monoton face for supported words, or the heavy system face for
    /// scripts it cannot draw. `isNeon` also selects fill versus outline stroke.
    private static func neonWordFont(
        _ word: String,
        at size: CGFloat
    ) -> (font: NSFont, isNeon: Bool) {
        let text = word.uppercased()
        if let neon = AppTypography.neonNSFont(size), neonCovers(text, font: neon) {
            return (neon, true)
        }
        return (NSFont.systemFont(ofSize: size, weight: .black), false)
    }

    private static func neonCovers(_ text: String, font: NSFont) -> Bool {
        let characters = Array(text.utf16)
        guard !characters.isEmpty else { return true }
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        return characters.withUnsafeBufferPointer { characters in
            glyphs.withUnsafeMutableBufferPointer { glyphs in
                CTFontGetGlyphsForCharacters(
                    font as CTFont,
                    characters.baseAddress!,
                    glyphs.baseAddress!,
                    characters.count
                )
            }
        }
    }

    /// A word's glyph outlines, flipped into Canvas space and centred on the
    /// layout slot. Stroking this path turns a normal filled face into tubing.
    private static func neonFallbackPath(
        _ word: String,
        font: NSFont,
        center: CGPoint
    ) -> Path {
        let attributed = NSAttributedString(
            string: word,
            attributes: [.font: font]
        )
        let line = CTLineCreateWithAttributedString(attributed)
        guard let runs = CTLineGetGlyphRuns(line) as? [CTRun] else {
            return Path()
        }
        var path = Path()

        for run in runs {
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else { continue }
            let attributes = CTRunGetAttributes(run) as NSDictionary
            guard let fontValue = attributes[kCTFontAttributeName as String],
                  CFGetTypeID(fontValue as CFTypeRef) == CTFontGetTypeID() else {
                continue
            }
            // `CTFont` is a Core Foundation type, so Swift cannot express this
            // as a conditional cast. The type ID check above is the guard.
            let runFont = fontValue as! CTFont
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            let range = CFRange(location: 0, length: count)
            CTRunGetGlyphs(run, range, &glyphs)
            CTRunGetPositions(run, range, &positions)
            for index in 0..<count {
                guard let glyph = CTFontCreatePathForGlyph(
                    runFont,
                    glyphs[index],
                    nil
                ) else { continue }
                var transform = CGAffineTransform(
                    a: 1,
                    b: 0,
                    c: 0,
                    d: -1,
                    tx: positions[index].x,
                    ty: -positions[index].y
                )
                if let flipped = glyph.copy(using: &transform) {
                    path.addPath(Path(flipped))
                }
            }
        }

        guard !path.isEmpty else { return path }
        let bounds = path.boundingRect
        let shift = CGAffineTransform(
            translationX: center.x - bounds.midX,
            y: center.y - bounds.midY
        )
        return path.applying(shift)
    }

    /// The three tube runs of the sign: the accent on even words, a companion
    /// hue on odd words, and a third hue for the frame.
    private struct NeonPalette {
        let primary: Color
        let secondary: Color
        let frame: Color

        func word(_ index: Int) -> Color {
            index.isMultiple(of: 2) ? primary : secondary
        }
    }

    /// A tube colour a little round the colour wheel. The frame and the odd
    /// words use different shifts, so a line can carry the pink/purple/yellow
    /// runs of a real neon sign rather than one flat outline.
    private static func neonHue(
        _ color: Color,
        shift: CGFloat,
        saturationFloor: CGFloat,
        brightnessFloor: CGFloat
    ) -> Color? {
        guard let converted = NSColor(color).usingColorSpace(.sRGB) else {
            return nil
        }
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        var alpha: CGFloat = 0
        converted.getHue(
            &hue,
            saturation: &saturation,
            brightness: &brightness,
            alpha: &alpha
        )
        guard saturation > 0.12 else { return nil }
        return Color(nsColor: NSColor(
            hue: (hue + shift + 1).truncatingRemainder(dividingBy: 1),
            saturation: max(saturation, saturationFloor),
            brightness: max(brightness, brightnessFloor),
            alpha: 1
        ))
    }

    /// The white theme's accent is chosen for a white background, so it is too
    /// dark to glow on the sign board. Lift it to a saturated, bright tube
    /// colour there; a colourless accent becomes white tubing.
    private static func neonAccent(_ color: Color) -> Color {
        neonHue(
            color,
            shift: 0,
            saturationFloor: 0.7,
            brightnessFloor: 0.95
        ) ?? .white
    }
}
