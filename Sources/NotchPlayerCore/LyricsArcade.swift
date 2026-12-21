import AppKit
import CoreText
import SwiftUI

extension LyricsRenderer {
    // MARK: - Arcade

    /// The line as 8-bit arcade letters. Press Start 2P is a true pixel face;
    /// a dark stroke and a hard offset shadow hold the blocks together on the
    /// neon cabinet screen behind them. The active word takes the coin-yellow
    /// accent and a soft halo, like a lit cabinet bulb. Arcade draws on its own
    /// screen rather than the lyric theme, so the black and white papers never
    /// show through the cabinet.
    static func drawArcade(
        _ frame: LyricFrame,
        accent: Color,
        size: CGSize,
        in context: inout GraphicsContext
    ) {
        let words = frame.words
        let revealed = frame.revealedWordCount
        guard revealed > 0 else { return }

        let compact = size.width < compactWidth
        let maxWidth = size.width * (compact ? 0.84 : 0.88)
        let maxHeight = size.height * (compact ? 0.58 : 0.48)
        let displayWords = words.map { $0.uppercased() }
        let rightToLeft = LyricScript.direction(of: frame.line?.text ?? "") == .rightToLeft
        // Coverage is a property of the face, not its point size; resolve it
        // once per word instead of once for every fitted-size probe.
        let coverageFace = AppTypography.arcadeNSFont(1)
        let coverage = Dictionary(
            displayWords.map { word in
                (word, !rightToLeft && arcadeCovers(word, font: coverageFace))
            },
            uniquingKeysWith: { first, _ in first }
        )

        func measuredWidth(_ word: String, at pointSize: CGFloat) -> CGFloat {
            arcadeWidth(word, at: pointSize, covered: coverage[word] ?? false)
        }

        let fitted = fittedFont(
            words: displayWords,
            maxWidth: maxWidth,
            maxHeight: maxHeight,
            ceiling: compact
                ? min(maxWidth / 5.2, maxHeight / 1.9)
                : min(maxWidth / 7.5, maxHeight / 2.2),
            floor: compact ? 8 : 14,
            lineHeight: 1.35,
            spacing: { $0 * 0.22 },
            width: measuredWidth
        )
        // Press Start 2P has square pixels. A whole-point size and a floor keep
        // them square instead of letting a fractional fit soften the blocks.
        let font = max(floor(fitted), compact ? 8 : 14)
        let spacing = font * 0.22
        let face = AppTypography.arcadeNSFont(font)
        let coveredWords = displayWords.map { coverage[$0] ?? false }
        let widths = zip(displayWords, coveredWords).map {
            arcadeWidth($0, at: font, covered: $1)
        }
        let rows = rowBreaks(widths: widths, maxWidth: maxWidth, spacing: spacing)
        let rowHeight = font * 1.35
        let startY = size.height * (compact ? 0.50 : 0.47)
            - CGFloat(rows.count - 1) * rowHeight / 2
        let active = min(frame.activeWord, revealed - 1)

        let outline = Color(red: 0.015, green: 0.01, blue: 0.045)
        let white = Color.white
        let unlitOpacity = 0.58
        let pixel = max(1, (font * 0.05).rounded())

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
                let fill = singing ? accent : white
                let covered = coveredWords[place.index]

                if covered, let face {
                    drawArcadeLine(
                        word,
                        font: face,
                        at: point,
                        canvas: size,
                        fill: NSColor(fill),
                        outline: NSColor(outline),
                        strokeWidth: -font * 0.05,
                        pixel: pixel,
                        opacity: lit ? 1 : unlitOpacity,
                        glow: singing ? NSColor(accent) : nil,
                        in: &context
                    )
                } else {
                    // A script Press Start 2P does not cover is drawn in the
                    // system monospaced face. It has no block body to stroke,
                    // so the white body carries the line on the dark screen.
                    drawArcadeFallback(
                        word,
                        font: font,
                        at: point,
                        fill: fill,
                        opacity: lit ? 1 : unlitOpacity,
                        in: &context
                    )
                }
            }
        }
    }

    /// One word drawn straight into Core Text so the outline is a real stroke
    /// around the pixel blocks. The shadow is a hard, unblurred offset: a soft
    /// glow would read as Neon Title, not as a cabinet sprite. The singing
    /// word alone gets a soft halo, so it reads as the lit bulb on the panel.
    private static func drawArcadeLine(
        _ word: String,
        font: NSFont,
        at point: CGPoint,
        canvas: CGSize,
        fill: NSColor,
        outline: NSColor,
        strokeWidth: CGFloat,
        pixel: CGFloat,
        opacity: CGFloat,
        glow: NSColor?,
        in context: inout GraphicsContext
    ) {
        let attributed = NSAttributedString(
            string: word,
            attributes: [
                .font: font,
                .foregroundColor: fill,
                .strokeColor: outline,
                .strokeWidth: strokeWidth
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
            // Core Text advances the text position after a draw. Reset it for
            // each pass, or the crisp word lands one word-width to the right
            // of its glow.
            let textPosition = CGPoint(
                x: (point.x - CGFloat(width) / 2).rounded(),
                y: (canvas.height - point.y - (ascent - descent) / 2).rounded()
            )
            if let glow {
                cg.saveGState()
                cg.textPosition = textPosition
                cg.setShadow(
                    offset: .zero,
                    blur: font.pointSize * 0.55,
                    color: glow.withAlphaComponent(0.85).cgColor
                )
                cg.setAlpha(opacity * 0.55)
                CTLineDraw(line, cg)
                cg.restoreGState()
            }
            cg.textPosition = textPosition
            let shadow = NSColor(red: 0.01, green: 0.005, blue: 0.04, alpha: 0.9)
            cg.setShadow(
                offset: CGSize(width: pixel, height: -pixel),
                blur: 0,
                color: shadow.cgColor
            )
            cg.setAlpha(opacity)
            CTLineDraw(line, cg)
            cg.restoreGState()
        }
    }

    /// The system face for a script Press Start 2P does not cover. The
    /// monospaced weight matches the cabinet's fixed-width lettering.
    private static func drawArcadeFallback(
        _ word: String,
        font: CGFloat,
        at point: CGPoint,
        fill: Color,
        opacity: CGFloat,
        in context: inout GraphicsContext
    ) {
        let face = Font.system(size: font, weight: .black, design: .monospaced)
        let body = context.resolve(Text(word).font(face).foregroundStyle(fill))
        context.drawLayer { layer in
            layer.opacity = opacity
            layer.draw(body, at: point, anchor: .center)
        }
    }

    private static func arcadeWidth(
        _ word: String,
        at size: CGFloat,
        covered: Bool
    ) -> CGFloat {
        let font = covered
            ? AppTypography.arcadeNSFont(size)
            : NSFont.monospacedSystemFont(ofSize: size, weight: .black)
        guard let font else { return 0 }
        return (word as NSString).size(withAttributes: [.font: font]).width
    }

    private static func arcadeCovers(_ text: String, font: NSFont?) -> Bool {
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
