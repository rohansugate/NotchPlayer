import AppKit
import CoreText
import SwiftUI

extension LyricsRenderer {
    // MARK: - Clouds

    /// The line as soft cloud letters. Sniglet ExtraBold gives the words their
    /// full, rounded bodies; a diffuse navy shadow replaces the hard arcade
    /// rim, so the line reads as cloud rather than as a pixel game. The line
    /// keeps its own case, because the lowercase is what makes the face soft.
    static func drawClouds(
        _ frame: LyricFrame,
        accent: Color,
        theme: LyricsTheme,
        sky: CloudsSky?,
        size: CGSize,
        in context: inout GraphicsContext
    ) {
        let words = frame.words
        let revealed = frame.revealedWordCount
        guard revealed > 0 else { return }

        let compact = size.width < compactWidth
        let maxWidth = size.width * (compact ? 0.84 : 0.88)
        let maxHeight = size.height * (compact ? 0.58 : 0.48)
        let displayWords = words
        let rightToLeft = LyricScript.direction(of: frame.line?.text ?? "") == .rightToLeft
        // Coverage is a property of the face, not its point size; resolve it
        // once per word instead of once for every fitted-size probe.
        let coverageFace = AppTypography.cloudNSFont(1)
        let coverage = Dictionary(
            displayWords.map { word in
                (word, !rightToLeft && cloudCovers(word, font: coverageFace))
            },
            uniquingKeysWith: { first, _ in first }
        )

        func measuredWidth(_ word: String, at pointSize: CGFloat) -> CGFloat {
            cloudWidth(word, at: pointSize, covered: coverage[word] ?? false)
        }

        let font = fittedFont(
            words: displayWords,
            maxWidth: maxWidth,
            maxHeight: maxHeight,
            ceiling: compact
                ? min(maxWidth / 4.6, maxHeight / 1.45)
                : min(maxWidth / 8.0, maxHeight / 2.0),
            floor: compact ? 9 : 15,
            lineHeight: 1.18,
            spacing: { $0 * 0.18 },
            width: measuredWidth
        )
        let spacing = font * 0.18
        let face = AppTypography.cloudNSFont(font)
        let coveredWords = displayWords.map { coverage[$0] ?? false }
        let widths = zip(displayWords, coveredWords).map {
            cloudWidth($0, at: font, covered: $1)
        }
        let rows = rowBreaks(widths: widths, maxWidth: maxWidth, spacing: spacing)
        let rowHeight = font * 1.18
        let startY = size.height * (compact ? 0.54 : 0.5)
            - CGFloat(rows.count - 1) * rowHeight / 2
        let active = min(frame.activeWord, revealed - 1)

        // A white body floats on the black stage and the sky. The white stage
        // uses the theme's dark ink instead, or the line would disappear.
        let body = sky == nil && theme == .white ? theme.foreground : Color.white
        let shadow = cloudShadow(sky: sky, theme: theme)
        let shadowBlur = font * (compact ? 0.10 : 0.12)
        let unlitOpacity = sky?.unlitOpacity ?? 0.4
        // A script Sniglet does not cover is drawn in the system face. On the
        // sky it gets a soft navy halo; the black and white stages already
        // paint a body that contrasts with their paper, so they need none.
        let fallbackBody = sky == nil ? theme.foreground : Color.white
        let fallbackHalo = sky?.rim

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
                let word = displayWords[place.index]
                let lit = place.index < revealed
                let singing = lit && place.index == active
                let fill = singing ? accent : body
                let covered = coveredWords[place.index]

                if covered, let face {
                    drawSoftCloudLine(
                        word,
                        font: face,
                        at: point,
                        canvas: size,
                        fill: NSColor(fill),
                        shadow: shadow,
                        blur: shadowBlur,
                        opacity: lit ? 1 : unlitOpacity,
                        in: &context
                    )
                } else {
                    drawSoftCloudFallback(
                        word,
                        font: font,
                        at: point,
                        fill: singing ? accent : fallbackBody,
                        halo: fallbackHalo,
                        blur: shadowBlur,
                        opacity: lit ? 1 : unlitOpacity,
                        in: &context
                    )
                }
            }
        }
    }

    /// The colour of the soft edge. On the sky it is the sky's own navy, held
    /// back to a haze; on black it is a cool blue that lifts the white body.
    /// The white stage needs no halo around its dark ink.
    private static func cloudShadow(sky: CloudsSky?, theme: LyricsTheme) -> NSColor? {
        if let sky { return NSColor(sky.rim).withAlphaComponent(0.42) }
        guard theme == .black else { return nil }
        return NSColor(red: 0.20, green: 0.48, blue: 0.86, alpha: 0.36)
    }

    /// One word drawn through Core Text so its diffuse shadow is a real blur
    /// around the glyphs, not a second face laid behind them. A centred shadow
    /// softens every edge and the counters, which is what makes the body read
    /// as a cloud instead of a hard sticker.
    private static func drawSoftCloudLine(
        _ word: String,
        font: NSFont,
        at point: CGPoint,
        canvas: CGSize,
        fill: NSColor,
        shadow: NSColor?,
        blur: CGFloat,
        opacity: CGFloat,
        in context: inout GraphicsContext
    ) {
        let attributed = NSAttributedString(
            string: word,
            attributes: [
                .font: font,
                .foregroundColor: fill
            ]
        )
        let line = CTLineCreateWithAttributedString(attributed)
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let width = CTLineGetTypographicBounds(
            line,
            &ascent,
            &descent,
            &leading
        )

        context.withCGContext { cg in
            cg.saveGState()
            // GraphicsContext is top-left, y down. Core Text draws from a
            // bottom-left baseline, so flip the whole canvas once and convert
            // the word's centre into that space.
            cg.translateBy(x: 0, y: canvas.height)
            cg.scaleBy(x: 1, y: -1)
            cg.textMatrix = .identity
            cg.textPosition = CGPoint(
                x: point.x - CGFloat(width) / 2,
                y: canvas.height - point.y - (ascent - descent) / 2
            )
            if let shadow {
                cg.setShadow(
                    offset: .zero,
                    blur: max(1, blur),
                    color: shadow.cgColor
                )
            }
            cg.setAlpha(opacity)
            CTLineDraw(line, cg)
            cg.restoreGState()
        }
    }

    /// The system face for a script Sniglet does not cover, so a Hebrew or CJK
    /// line still reads instead of turning into missing glyphs. On the sky the
    /// body sits on a soft navy haze; on white it is the theme's dark ink.
    private static func drawSoftCloudFallback(
        _ word: String,
        font: CGFloat,
        at point: CGPoint,
        fill: Color,
        halo: Color?,
        blur: CGFloat,
        opacity: CGFloat,
        in context: inout GraphicsContext
    ) {
        let face = Font.system(size: font, weight: .bold, design: .rounded)
        if let halo {
            let edge = context.resolve(Text(word).font(face).foregroundStyle(halo))
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: max(1, blur)))
                layer.opacity = opacity * 0.6
                layer.draw(edge, at: point, anchor: .center)
            }
        }
        let body = context.resolve(Text(word).font(face).foregroundStyle(fill))
        context.drawLayer { layer in
            layer.opacity = opacity
            layer.draw(body, at: point, anchor: .center)
        }
    }

    private static func cloudWidth(
        _ word: String,
        at size: CGFloat,
        covered: Bool
    ) -> CGFloat {
        let font = covered
            ? AppTypography.cloudNSFont(size)
            : NSFont.systemFont(ofSize: size, weight: .bold)
        guard let font else { return 0 }
        return (word as NSString).size(withAttributes: [.font: font]).width
    }

    private static func cloudCovers(_ text: String, font: NSFont?) -> Bool {
        guard let font else { return false }
        let characters = Array(text.utf16)
        guard !characters.isEmpty else { return true }
        let count = characters.count
        var glyphs = [CGGlyph](repeating: 0, count: count)
        return characters.withUnsafeBufferPointer { characters in
            glyphs.withUnsafeMutableBufferPointer { glyphs in
                guard let characters = characters.baseAddress,
                      let glyphs = glyphs.baseAddress else { return false }
                return CTFontGetGlyphsForCharacters(
                    font as CTFont,
                    characters,
                    glyphs,
                    count
                )
            }
        }
    }
}
