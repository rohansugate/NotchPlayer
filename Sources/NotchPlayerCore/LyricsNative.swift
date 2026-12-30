import AppKit
import SwiftUI

/// The dark board, bubbles and cards the Native Apps style paints. The style
/// brings its own surfaces — chat bubbles, a note and a now playing card — so
/// the Black and White lyric themes never show through, like Arcade, Terminal
/// and Newspaper Match Cut.
enum NativePalette {
    static let background = Color(red: 0.031, green: 0.031, blue: 0.039)
    static let ink = Color.white
    static let incoming = Color(red: 0.176, green: 0.176, blue: 0.196)
    static let outgoing = Color(red: 0.090, green: 0.455, blue: 0.910)
    static let notesHeader = Color(red: 0.706, green: 0.565, blue: 0.118)
    static let notesBody = Color(red: 0.145, green: 0.137, blue: 0.094)
    static let notesInk = Color(red: 0.070, green: 0.058, blue: 0.020)
}

extension LyricsRenderer {
    // MARK: - Native Apps

    /// One previous line in the stack: a chat bubble on one side, or a note.
    private struct NativeBubble {
        var index: Int
        var notes: Bool
        var leading: Bool
        var words: [String]
        var rows: [[Int]]
        var widths: [CGFloat]
        var font: CGFloat
        var spacing: CGFloat
        var lineHeight: CGFloat
        var hPad: CGFloat
        var vPad: CGFloat
        var headerHeight: CGFloat
        var width: CGFloat
        var height: CGFloat
        var rightToLeft: Bool
    }

    /// Draws the Native Apps style: the lines before the sung one stay as
    /// chat bubbles, every fourth as a note, and the line being sung sits in a
    /// now playing card tinted from the album.
    static func drawNative(
        _ frame: LyricFrame,
        lines: [LyricLine],
        size: CGSize,
        accent: Color,
        trackTitle: String?,
        trackArtist: String?,
        in context: inout GraphicsContext
    ) {
        guard let current = frame.line else { return }
        let words = frame.words
        guard !words.isEmpty else { return }
        let revealed = frame.revealedWordCount
        let index = max(frame.index, 0)
        // The intro stays empty until the first word arrives.
        if revealed == 0 && index == 0 { return }

        let compact = size.width < compactWidth
        let short = size.height < 240
        let width = size.width
        let height = size.height

        let columnWidth = compact
            ? width - 2 * width * 0.055
            : min(width * (short ? 0.74 : 0.56), short ? width : 920)
        let columnLeft = (width - columnWidth) / 2
        let columnRight = columnLeft + columnWidth

        let bubbleFont: CGFloat
        let cardBase: CGFloat
        if compact {
            bubbleFont = 12
            cardBase = 13
        } else if short {
            bubbleFont = 12
            cardBase = 13.5
        } else {
            bubbleFont = min(34, max(18, height * 0.030))
            cardBase = bubbleFont * 1.12
        }

        func measure(_ text: String, _ font: CGFloat, _ weight: NSFont.Weight) -> CGFloat {
            let face = NSFont.systemFont(ofSize: font, weight: weight)
            return (text as NSString).size(withAttributes: [.font: face]).width
        }

        func rowWidth(_ row: [Int], _ widths: [CGFloat], _ spacing: CGFloat) -> CGFloat {
            row.reduce(CGFloat(0)) { $0 + (widths.indices.contains($1) ? widths[$1] : 0) }
                + spacing * CGFloat(max(row.count - 1, 0))
        }

        /// Places one row's words inside `left...right`. A right-to-left row
        /// starts at the right edge so its first word stays rightmost.
        func placeRow(
            _ row: [Int],
            widths: [CGFloat],
            spacing: CGFloat,
            left: CGFloat,
            right: CGFloat,
            rightToLeft: Bool
        ) -> [(index: Int, x: CGFloat)] {
            let total = rowWidth(row, widths, spacing)
            var x = rightToLeft ? right - total : left
            var places: [(index: Int, x: CGFloat)] = []
            for i in (rightToLeft ? Array(row.reversed()) : row) {
                guard widths.indices.contains(i) else { continue }
                places.append((i, x + widths[i] / 2))
                x += widths[i] + spacing
            }
            return places
        }

        func truncated(
            _ text: String,
            font: CGFloat,
            weight: NSFont.Weight,
            maxWidth: CGFloat
        ) -> String {
            guard measure(text, font, weight) > maxWidth else { return text }
            var cut = text
            while cut.count > 1, measure(cut + "…", font, weight) > maxWidth {
                cut.removeLast()
            }
            return cut + "…"
        }

        // The now playing card. Its lyric font shrinks until the longest word
        // fits the card width and the whole card fits the surface.
        let cardWidth = columnWidth * (compact ? 0.82 : 0.62)
        let titleFont = cardBase * 0.38
        let artistFont = cardBase * 0.32
        let iconSide = cardBase * 0.80
        let headerHeight = max(iconSide, titleFont * 1.20 + artistFont * 1.12)
        let topReserve: CGFloat = compact ? 24 : 0
        let verticalPad = height * (compact ? 0.03 : short ? 0.05 : 0.06)
        let availableHeight = max(1, height - topReserve - 2 * verticalPad)
        let maxCardHeight = availableHeight * (compact ? 0.94 : 0.88)

        var lyricFont = cardBase
        var cardPad = lyricFont * 0.62
        var headerGap = lyricFont * 0.55
        var lyricLineHeight = lyricFont * 1.22
        var lyricSpacing = lyricFont * 0.26
        var rowsPlan: [[Int]] = []
        var wordWidths: [CGFloat] = []
        var cardHeight: CGFloat = 0
        var attempts = 0
        while attempts < 80 {
            let spacing = lyricFont * 0.26
            let pad = lyricFont * 0.62
            let lineHeight = lyricFont * 1.22
            let gap = lyricFont * 0.55
            let textWidth = max(1, cardWidth - 2 * pad)
            let widths = words.map { measure($0, lyricFont, .regular) }
            if !widths.contains(where: { $0 > textWidth }) {
                let rows = rowBreaks(widths: widths, maxWidth: textWidth, spacing: spacing)
                let card = pad * 2 + headerHeight + gap + CGFloat(rows.count) * lineHeight
                if card <= maxCardHeight || lyricFont <= 4 {
                    rowsPlan = rows
                    wordWidths = widths
                    cardPad = pad
                    headerGap = gap
                    lyricLineHeight = lineHeight
                    lyricSpacing = spacing
                    cardHeight = card
                    break
                }
            }
            lyricFont *= 0.9
            attempts += 1
        }
        guard cardHeight > 0 else { return }

        // The lines before the sung one, newest first, until the stack fits.
        let maxPrevious = compact ? 2 : short ? 3 : 5
        let maxRows = compact ? 1 : 2
        let maxBubbleWidth = columnWidth * 0.64

        func makeBubble(_ i: Int) -> NativeBubble {
            let line = lines[i]
            let notes = i % 4 == 2
            let leading = i % 2 == 0
            let sourceWords = LyricScript.words(of: line.text)
            let rightToLeft = LyricScript.direction(of: line.text) == .rightToLeft
            let minFont = max(4, bubbleFont * 0.58)
            var font = bubbleFont
            var chosenWords: [String] = []
            var chosenRows: [[Int]] = []
            var chosenWidths: [CGFloat] = []
            var chosenSpacing = font * 0.26
            var chosenHPad = font * 0.70
            while true {
                let notesPad = font * (notes ? 0.62 : 0.70)
                let spacing = font * 0.26
                let textWidth = max(1, maxBubbleWidth - 2 * notesPad)
                let widths = sourceWords.map { measure($0, font, .regular) }
                let fitsWords = !widths.contains(where: { $0 > textWidth })
                let rows = fitsWords
                    ? rowBreaks(widths: widths, maxWidth: textWidth, spacing: spacing)
                    : []
                if fitsWords && (rows.count <= maxRows || font <= minFont || rows.isEmpty) {
                    chosenWords = sourceWords
                    chosenWidths = widths
                    chosenRows = Array(rows.prefix(maxRows))
                    chosenSpacing = spacing
                    chosenHPad = notesPad
                    break
                }
                font *= 0.9
            }
            let lineHeight = font * 1.24
            let widest = chosenRows.map { rowWidth($0, chosenWidths, chosenSpacing) }.max() ?? 0
            if notes {
                let headerFont = font * 0.46
                let label = "Notes · Lyrics Notebook"
                let labelWidth = measure(label, headerFont, .semibold)
                let header = max(font * 1.55, headerFont * 1.25 + font * 0.5)
                let vPad = font * 0.55
                let bubbleWidth = min(
                    maxBubbleWidth,
                    max(widest + 2 * chosenHPad, labelWidth + chosenHPad * 1.8)
                )
                return NativeBubble(
                    index: i,
                    notes: true,
                    leading: leading,
                    words: chosenWords,
                    rows: chosenRows,
                    widths: chosenWidths,
                    font: font,
                    spacing: chosenSpacing,
                    lineHeight: lineHeight,
                    hPad: chosenHPad,
                    vPad: vPad,
                    headerHeight: header,
                    width: bubbleWidth,
                    height: header + vPad * 2 + CGFloat(chosenRows.count) * lineHeight,
                    rightToLeft: rightToLeft
                )
            }
            let vPad = font * 0.52
            let bubbleWidth = max(
                min(maxBubbleWidth, widest + 2 * chosenHPad),
                font * 1.4
            )
            return NativeBubble(
                index: i,
                notes: false,
                leading: leading,
                words: chosenWords,
                rows: chosenRows,
                widths: chosenWidths,
                font: font,
                spacing: chosenSpacing,
                lineHeight: lineHeight,
                hPad: chosenHPad,
                vPad: vPad,
                headerHeight: 0,
                width: bubbleWidth,
                height: CGFloat(chosenRows.count) * lineHeight + 2 * vPad,
                rightToLeft: rightToLeft
            )
        }

        var bubbles: [NativeBubble] = []
        if index > 0 {
            let lower = max(0, index - maxPrevious)
            for i in stride(from: index - 1, through: lower, by: -1) where lines.indices.contains(i) {
                bubbles.append(makeBubble(i))
            }
        }
        let bubbleGap = bubbleFont * (compact ? 0.55 : 0.78)
        func stackHeight(_ list: [NativeBubble]) -> CGFloat {
            list.reduce(cardHeight) { $0 + $1.height + bubbleGap }
        }
        while !bubbles.isEmpty && stackHeight(bubbles) > availableHeight {
            bubbles.removeLast()
        }
        let totalHeight = stackHeight(bubbles)
        let areaTop = topReserve + verticalPad
        let areaHeight = height - areaTop - verticalPad
        var y = areaTop + max(0, (areaHeight - totalHeight) / 2)

        // Old lines fade with their distance from the sung one.
        func fade(_ distance: Int) -> Double {
            switch distance {
            case ...1: return 1.0
            case 2: return 0.56
            case 3: return 0.36
            case 4: return 0.23
            case 5: return 0.14
            default: return 0.08
            }
        }

        for bubble in bubbles.reversed() {
            let x = bubble.leading ? columnLeft : columnRight - bubble.width
            let rect = CGRect(x: x, y: y, width: bubble.width, height: bubble.height)
            let radius = bubble.font * (bubble.notes ? 0.70 : 0.95)
            let textLeft = rect.minX + bubble.hPad
            let textRight = rect.maxX - bubble.hPad
            let bodyTop = rect.minY + bubble.headerHeight + bubble.vPad
            let opacity = fade(max(index - bubble.index, 1))
            context.drawLayer { layer in
                layer.opacity = opacity
                if bubble.notes {
                    let shape = Path(roundedRect: rect, cornerRadius: radius)
                    layer.fill(shape, with: .color(NativePalette.notesBody))
                    var header = layer
                    header.clip(to: shape)
                    header.fill(
                        Path(CGRect(
                            x: rect.minX,
                            y: rect.minY,
                            width: rect.width,
                            height: bubble.headerHeight
                        )),
                        with: .color(NativePalette.notesHeader)
                    )
                    let label = layer.resolve(
                        Text("Notes · Lyrics Notebook")
                            .font(.system(size: bubble.font * 0.46, weight: .semibold))
                            .foregroundStyle(NativePalette.notesInk)
                    )
                    layer.draw(
                        label,
                        at: CGPoint(
                            x: rect.minX + bubble.hPad * 0.85,
                            y: rect.minY + bubble.headerHeight / 2
                        ),
                        anchor: .leading
                    )
                } else {
                    let colour = bubble.leading ? NativePalette.incoming : NativePalette.outgoing
                    layer.fill(
                        Path(roundedRect: rect, cornerRadius: radius),
                        with: .color(colour)
                    )
                    // The little tail at the outer bottom corner.
                    let tail = bubble.leading
                        ? CGRect(
                            x: rect.minX - bubble.font * 0.24,
                            y: rect.maxY - bubble.font * 0.44,
                            width: bubble.font * 0.56,
                            height: bubble.font * 0.44
                        )
                        : CGRect(
                            x: rect.maxX - bubble.font * 0.32,
                            y: rect.maxY - bubble.font * 0.44,
                            width: bubble.font * 0.56,
                            height: bubble.font * 0.44
                        )
                    layer.fill(Path(ellipseIn: tail), with: .color(colour))
                }
                for (r, row) in bubble.rows.enumerated() {
                    let centreY = bodyTop + (CGFloat(r) + 0.5) * bubble.lineHeight
                    for place in placeRow(
                        row,
                        widths: bubble.widths,
                        spacing: bubble.spacing,
                        left: textLeft,
                        right: textRight,
                        rightToLeft: bubble.rightToLeft
                    ) {
                        guard bubble.words.indices.contains(place.index) else { continue }
                        let text = layer.resolve(
                            Text(bubble.words[place.index])
                                .font(.system(size: bubble.font, weight: .regular))
                                .foregroundStyle(NativePalette.ink)
                        )
                        layer.draw(text, at: CGPoint(x: place.x, y: centreY), anchor: .center)
                    }
                }
            }
            y += bubble.height + bubbleGap
        }

        // The now playing card: the sung line over an album-tinted gradient.
        let cardX = index % 2 == 0 ? columnLeft : columnRight - cardWidth
        let cardRect = CGRect(x: cardX, y: y, width: cardWidth, height: cardHeight)
        let cardRadius = min(cardBase * 0.95, cardHeight * 0.34)
        let cardShape = Path(roundedRect: cardRect, cornerRadius: cardRadius)
        let shadowRect = cardRect.offsetBy(dx: 0, dy: cardBase * 0.30)
        context.fill(
            Path(roundedRect: shadowRect, cornerRadius: cardRadius),
            with: .color(.black.opacity(0.42))
        )
        context.fill(
            cardShape,
            with: .linearGradient(
                Gradient(colors: [accent.opacity(0.98), accent.opacity(0.58)]),
                startPoint: CGPoint(x: cardRect.minX, y: cardRect.minY),
                endPoint: CGPoint(x: cardRect.maxX, y: cardRect.maxY)
            )
        )
        context.fill(
            cardShape,
            with: .linearGradient(
                Gradient(colors: [.clear, Color.black.opacity(0.42)]),
                startPoint: CGPoint(x: cardRect.minX, y: cardRect.minY),
                endPoint: CGPoint(x: cardRect.maxX, y: cardRect.maxY)
            )
        )
        let ring = max(1, cardBase * 0.10)
        let halo = cardRect.insetBy(dx: -ring * 0.6, dy: -ring * 0.6)
        context.stroke(
            Path(roundedRect: halo, cornerRadius: cardRadius + ring * 0.6),
            with: .color(.white.opacity(0.16)),
            style: StrokeStyle(lineWidth: ring * 1.2)
        )
        let ringRect = cardRect.insetBy(dx: ring / 2, dy: ring / 2)
        context.stroke(
            Path(roundedRect: ringRect, cornerRadius: max(0, cardRadius - ring / 2)),
            with: .color(.white.opacity(0.80)),
            style: StrokeStyle(lineWidth: ring)
        )

        // The header: music icon, song and artist, then the level bars.
        let headerTop = cardRect.minY + cardPad
        let headerMidY = headerTop + headerHeight / 2
        let iconRect = CGRect(
            x: cardRect.minX + cardPad,
            y: headerMidY - iconSide / 2,
            width: iconSide,
            height: iconSide
        )
        context.fill(
            Path(roundedRect: iconRect, cornerRadius: iconSide * 0.24),
            with: .color(.white.opacity(0.20))
        )
        let glyph = context.resolve(
            Text("♫")
                .font(.system(size: iconSide * 0.58, weight: .semibold))
                .foregroundStyle(.white)
        )
        context.draw(glyph, at: CGPoint(x: iconRect.midX, y: iconRect.midY), anchor: .center)

        let eqBars = 5
        let eqBarW = max(1.2, cardBase * 0.085)
        let eqGap = eqBarW * 0.72
        let eqWidth = CGFloat(eqBars) * eqBarW + CGFloat(eqBars - 1) * eqGap
        let eqRight = cardRect.maxX - cardPad
        let eqBlockHeight = min(iconSide * 0.82, headerHeight)
        let eqBottom = headerMidY + eqBlockHeight / 2
        let titleText = (trackTitle?.isEmpty == false) ? trackTitle! : "Now Playing"
        let artistText = (trackArtist?.isEmpty == false) ? trackArtist! : "Notch Player"
        let textX = iconRect.maxX + cardBase * 0.34
        let textMax = max(1, eqRight - eqWidth - cardBase * 0.28 - textX)
        let title = truncated(titleText, font: titleFont, weight: .semibold, maxWidth: textMax)
        let artist = truncated(artistText, font: artistFont, weight: .regular, maxWidth: textMax)
        let textStackHeight = titleFont * 1.20 + artistFont * 1.12
        let stackTop = headerMidY - textStackHeight / 2
        context.draw(
            context.resolve(
                Text(title)
                    .font(.system(size: titleFont, weight: .semibold))
                    .foregroundStyle(.white)
            ),
            at: CGPoint(x: textX, y: stackTop + titleFont * 0.60),
            anchor: .leading
        )
        context.draw(
            context.resolve(
                Text(artist)
                    .font(.system(size: artistFont, weight: .regular))
                    .foregroundStyle(.white.opacity(0.72))
            ),
            at: CGPoint(
                x: textX,
                y: stackTop + titleFont * 1.20 + artistFont * 0.56
            ),
            anchor: .leading
        )

        let barBase: [Double] = [0.45, 0.78, 0.58, 0.95, 0.66]
        for bar in 0..<eqBars {
            let phase = frame.progress * 2 * Double.pi + Double(bar) * 1.3
            let wave = 0.5 + 0.5 * sin(phase)
            let fraction = barBase[bar % barBase.count] * (0.62 + 0.38 * wave)
            let barHeight = max(eqBarW, eqBlockHeight * CGFloat(fraction))
            let barRect = CGRect(
                x: eqRight - eqWidth + CGFloat(bar) * (eqBarW + eqGap),
                y: eqBottom - barHeight,
                width: eqBarW,
                height: barHeight
            )
            context.fill(
                Path(roundedRect: barRect, cornerRadius: eqBarW / 2),
                with: .color(.white.opacity(0.92))
            )
        }

        // The lyric line, word by word: sung words are white, the rest wait
        // faint in place so the line never reflows.
        let lyricLeft = cardRect.minX + cardPad
        let lyricRight = cardRect.maxX - cardPad
        let rowsTop = headerTop + headerHeight + headerGap
        let rightToLeft = LyricScript.direction(of: current.text) == .rightToLeft
        let active = min(max(frame.activeWord, 0), max(revealed - 1, 0))
        for (r, row) in rowsPlan.enumerated() {
            let centreY = rowsTop + (CGFloat(r) + 0.5) * lyricLineHeight
            for place in placeRow(
                row,
                widths: wordWidths,
                spacing: lyricSpacing,
                left: lyricLeft,
                right: lyricRight,
                rightToLeft: rightToLeft
            ) {
                guard words.indices.contains(place.index) else { continue }
                let lit = place.index < revealed
                let colour: Color = lit
                    ? (place.index == active ? .white : .white.opacity(0.95))
                    : .white.opacity(0.30)
                let text = context.resolve(
                    Text(words[place.index])
                        .font(.system(size: lyricFont, weight: .regular))
                        .foregroundStyle(colour)
                )
                context.draw(text, at: CGPoint(x: place.x, y: centreY), anchor: .center)
            }
        }
    }
}
