import AppKit
import SwiftUI

/// The newsprint the Newspaper Match Cut style paints on. The style has its own
/// paper, ink and marker, so the Black and White lyric themes never show
/// through, like Arcade and Terminal.
enum NewspaperPalette {
    static let paper = Color(red: 0.937, green: 0.910, blue: 0.845)
    static let clipping = Color(red: 0.974, green: 0.956, blue: 0.910)
    static let ink = Color(red: 0.085, green: 0.078, blue: 0.070)
    static let mutedInk = Color(red: 0.29, green: 0.26, blue: 0.22)
    static let marker = Color(red: 1.00, green: 0.85, blue: 0.23)
    static let red = Color(red: 0.68, green: 0.16, blue: 0.12)
}

/// The stable look of a newspaper page, seeded from the line number so each
/// cut lands on a fresh layout while the clipping stays in the same place.
private enum NewspaperDeck {
    static let names = ["THE DAILY NOTCH", "THE EVENING NOTE", "THE MORNING LYRIC", "THE NOTCH TRIBUNE"]
    static let kickers = ["EXCLUSIVE", "BREAKING NEWS", "LATE EDITION", "SPECIAL REPORT"]
}

/// A tiny seeded generator: the page layout stays the same from frame to frame
/// for one line, and changes when the line changes.
private struct NewspaperDice {
    private var state: UInt64

    init(seed: Int) {
        state = UInt64(truncatingIfNeeded: seed) &* 0x9E37_79B9_7F4A_7C15
            &+ 0xBF58_476D_1CE4_E5B9
    }

    mutating func next() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double((state >> 33) & 0xFFFF) / 65535
    }
}

/// The page behind the lyric clipping. Painted on its own so the intro and the
/// empty state still show newsprint, while the Canvas draws nothing until the
/// first word is sung.
struct NewspaperBackdrop: View {
    var body: some View {
        Canvas { context, size in
            var mutable = context
            LyricsRenderer.drawNewspaperPage(index: 0, size: size, in: &mutable)
        }
        .accessibilityHidden(true)
    }
}

extension LyricsRenderer {
    // MARK: - Newspaper Match Cut

    /// The fixed clipping box. Its place and size depend on the surface, never
    /// on the line, so the headline stays put while the page behind it cuts.
    static func newspaperPanelRect(size: CGSize) -> CGRect {
        let compact = size.width < compactWidth
        let short = size.height < 240
        let width = size.width * (compact ? 0.86 : 0.70)
        let height = size.height * (short ? 0.46 : 0.32)
        let centreY = size.height * 0.52
        return CGRect(
            x: (size.width - width) / 2,
            y: centreY - height / 2,
            width: width,
            height: height
        )
    }

    /// The newspaper page: masthead, edition line, fake columns and a photo
    /// box. Everything is seeded by the line index so the same line keeps one
    /// front page and the next line cuts to another.
    static func drawNewspaperPage(
        index: Int,
        size: CGSize,
        in context: inout GraphicsContext
    ) {
        AppTypography.register()
        let compact = size.width < compactWidth
        let short = size.height < 240
        let page = abs(index)
        var dice = NewspaperDice(seed: page &* 97 &+ 13)

        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .color(NewspaperPalette.paper)
        )

        // Sparse paper grain, kept away from the edges so the flat paper stays
        // the sampled background on every surface.
        let margin = size.width * (compact ? 0.055 : 0.05)
        let grainInset = max(4, margin * 0.4)
        let grainCount = min(140, max(24, Int(size.width * size.height / 9000)))
        var grain = Path()
        for _ in 0..<grainCount {
            let x = grainInset + dice.next() * (size.width - 2 * grainInset)
            let y = grainInset + dice.next() * (size.height - 2 * grainInset)
            let radius = max(0.35, dice.next() * max(0.6, size.height * 0.0018))
            grain.addEllipse(in: CGRect(x: x, y: y, width: radius * 2, height: radius * 2))
        }
        context.fill(grain, with: .color(NewspaperPalette.mutedInk.opacity(0.10)))

        let top = compact ? max(20, size.height * 0.12) : max(14, size.height * 0.045)
        let titleSize = min(compact ? 15 : 52, max(compact ? 11 : 16, size.height * 0.075))
        let title = NewspaperDeck.names[page % NewspaperDeck.names.count]
        let titleText = context.resolve(
            Text(title)
                .font(AppTypography.letters(titleSize))
                .foregroundStyle(NewspaperPalette.ink)
        )
        context.draw(
            titleText,
            at: CGPoint(x: size.width / 2, y: top + titleSize * 0.55),
            anchor: .center
        )

        let ruleY = top + titleSize * 1.08
        let thick = max(0.75, size.height * 0.0016)
        let fine = max(0.4, thick * 0.45)
        let gapRule = max(1, size.height * 0.003)
        var rule = Path()
        rule.move(to: CGPoint(x: margin, y: ruleY))
        rule.addLine(to: CGPoint(x: size.width - margin, y: ruleY))
        context.stroke(
            rule,
            with: .color(NewspaperPalette.ink.opacity(0.82)),
            style: StrokeStyle(lineWidth: thick)
        )
        rule = Path()
        rule.move(to: CGPoint(x: margin, y: ruleY + thick + gapRule))
        rule.addLine(to: CGPoint(x: size.width - margin, y: ruleY + thick + gapRule))
        context.stroke(
            rule,
            with: .color(NewspaperPalette.ink.opacity(0.55)),
            style: StrokeStyle(lineWidth: fine)
        )

        let editionSize = min(10, max(5.5, titleSize * 0.34))
        let editionY = ruleY + thick + gapRule + 2 + editionSize * 0.55
        let editionFont = AppTypography.interface(editionSize, weight: .medium)
        let editionInk = NewspaperPalette.ink.opacity(0.76)
        let left = context.resolve(
            Text("VOL. \(page % 12 + 1) · NO. \(page % 7 + 1)")
                .font(editionFont)
                .foregroundStyle(editionInk)
        )
        let right = context.resolve(
            Text(page % 2 == 0 ? "LATE EDITION" : "MORNING EDITION")
                .font(editionFont)
                .foregroundStyle(editionInk)
        )
        context.draw(left, at: CGPoint(x: margin, y: editionY), anchor: .leading)
        context.draw(right, at: CGPoint(x: size.width - margin, y: editionY), anchor: .trailing)
        if !compact && size.width > 900 {
            let centre = context.resolve(
                Text("WEDNESDAY · PAGE 1")
                    .font(editionFont)
                    .foregroundStyle(editionInk)
            )
            context.draw(centre, at: CGPoint(x: size.width / 2, y: editionY), anchor: .center)
        }

        let contentTop = editionY + editionSize * 0.8 + max(3, size.height * 0.008)
        let contentBottom = size.height - (compact ? 10 : max(12, size.height * 0.035))
        guard contentBottom > contentTop + 4 else { return }

        // Three columns of fake body copy. The clipping sits over their middle
        // and the cut pages show through above, below and beside it.
        let gap = size.width * (compact ? 0.028 : 0.022)
        let columnWidth = (size.width - 2 * margin - gap * 2) / 3
        let lineHeight = max(1, min(4, size.height * 0.0052))
        let rowPitch = lineHeight + max(2.5, min(11, size.height * 0.016))
        for column in 0..<3 {
            let x = margin + CGFloat(column) * (columnWidth + gap)
            var y = contentTop
            if dice.next() > 0.35 {
                let headHeight = max(lineHeight * 1.4, min(rowPitch * 2.2, lineHeight * 3 + rowPitch) * 0.42)
                let headWidth = columnWidth * (0.55 + dice.next() * 0.35)
                let head = CGRect(x: x, y: y, width: headWidth, height: headHeight)
                context.fill(
                    Path(roundedRect: head, cornerRadius: max(0.4, lineHeight * 0.25)),
                    with: .color(NewspaperPalette.ink.opacity(0.52))
                )
                y += headHeight + rowPitch * 0.4
                if dice.next() > 0.5 {
                    let subWidth = columnWidth * (0.35 + dice.next() * 0.4)
                    let sub = CGRect(x: x, y: y, width: subWidth, height: max(lineHeight * 0.9, 1))
                    context.fill(
                        Path(roundedRect: sub, cornerRadius: max(0.3, lineHeight * 0.2)),
                        with: .color(NewspaperPalette.ink.opacity(0.40))
                    )
                    y += sub.height + rowPitch * 0.5
                }
            }
            var columnPath = Path()
            while y + lineHeight <= contentBottom {
                if dice.next() < 0.08 {
                    y += rowPitch * 0.8
                    continue
                }
                let width = columnWidth * (0.62 + dice.next() * 0.38)
                columnPath.addRoundedRect(
                    in: CGRect(x: x, y: y, width: width, height: lineHeight),
                    cornerSize: CGSize(width: lineHeight / 2, height: lineHeight / 2)
                )
                y += rowPitch
            }
            context.fill(
                columnPath,
                with: .color(NewspaperPalette.mutedInk.opacity(0.34))
            )
        }

        // The photo box moves corner on each cut: below the clipping on a short
        // surface, and in a corner band on the full-screen stage.
        let panel = newspaperPanelRect(size: size)
        let variant = page % 4
        let photo: CGRect
        if short || compact {
            let bandTop = panel.maxY + max(2, size.height * 0.01)
            let available = contentBottom - bandTop
            if available > 6 {
                let height = min(available - 2, size.height * 0.17)
                let width = min(size.width * 0.26, height * 2.6)
                let x = variant % 2 == 0 ? margin : size.width - margin - width
                photo = CGRect(
                    x: x,
                    y: bandTop + (available - height) / 2,
                    width: width,
                    height: height
                )
            } else {
                photo = .zero
            }
        } else {
            let height = min(size.height * 0.17, 190)
            let width = min(size.width * 0.15, height * 1.35)
            let topBand = panel.minY - contentTop
            let bottomBand = contentBottom - panel.maxY
            if variant < 2, topBand > height + 8 {
                let y = contentTop + (topBand - height) / 2
                let x = variant == 0 ? margin : size.width - margin - width
                photo = CGRect(x: x, y: y, width: width, height: height)
            } else if bottomBand > height + 8 {
                let y = panel.maxY + (bottomBand - height) / 2
                let x = variant % 2 == 0 ? size.width - margin - width : margin
                photo = CGRect(x: x, y: y, width: width, height: height)
            } else {
                photo = .zero
            }
        }

        if !photo.isEmpty {
            var layer = context
            layer.clip(to: Path(photo))
            layer.fill(
                Path(photo),
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.36, green: 0.34, blue: 0.31),
                        Color(red: 0.69, green: 0.65, blue: 0.59)
                    ]),
                    startPoint: CGPoint(x: photo.minX, y: photo.minY),
                    endPoint: CGPoint(x: photo.maxX, y: photo.maxY)
                )
            )
            let head = min(photo.width, photo.height) * 0.30
            layer.fill(
                Path(ellipseIn: CGRect(
                    x: photo.midX - head * 0.55,
                    y: photo.minY + photo.height * 0.14,
                    width: head * 1.1,
                    height: head * 1.1
                )),
                with: .color(NewspaperPalette.ink.opacity(0.34))
            )
            let shoulders = CGRect(
                x: photo.midX - head * 1.05,
                y: photo.minY + photo.height * 0.14 + head * 1.05,
                width: head * 2.1,
                height: photo.height * 0.7
            )
            layer.fill(
                Path(roundedRect: shoulders, cornerRadius: head * 0.5),
                with: .color(NewspaperPalette.ink.opacity(0.34))
            )
            for row in 0..<4 {
                let y = photo.minY + photo.height * (0.16 + CGFloat(row) * 0.2)
                var band = Path()
                band.move(to: CGPoint(x: photo.minX, y: y))
                band.addLine(to: CGPoint(x: photo.maxX, y: y))
                layer.stroke(
                    band,
                    with: .color(NewspaperPalette.paper.opacity(0.16)),
                    style: StrokeStyle(lineWidth: max(0.5, photo.height * 0.01))
                )
            }
            context.stroke(
                Path(photo),
                with: .color(NewspaperPalette.ink.opacity(0.55)),
                style: StrokeStyle(lineWidth: max(0.75, size.height * 0.0013))
            )
        }
    }

    /// The lyric as a newspaper clipping: a cut panel in a fixed spot, with a
    /// kicker and the line as its headline. The sung word sits on a marker
    /// strip; words not yet reached stay faint so the headline never reflows.
    static func drawNewspaper(
        _ frame: LyricFrame,
        size: CGSize,
        drawsPage: Bool = true,
        in context: inout GraphicsContext
    ) {
        guard frame.line != nil, frame.revealedWordCount > 0 else { return }
        let index = max(frame.index, 0)
        // With the desktop album art on, the page is skipped and only the
        // clipping is cut onto the art behind it.
        if drawsPage {
            drawNewspaperPage(index: index, size: size, in: &context)
        }

        let compact = size.width < compactWidth
        let page = abs(index)
        let panel = newspaperPanelRect(size: size)
        let shadowOffset = max(1.5, min(5, size.height * 0.006))
        let radius = max(1, size.height * 0.006)
        let shadow = panel.offsetBy(dx: shadowOffset * 0.7, dy: shadowOffset)
        context.fill(
            Path(roundedRect: shadow, cornerRadius: radius),
            with: .color(NewspaperPalette.ink.opacity(0.20))
        )
        context.fill(
            Path(roundedRect: panel, cornerRadius: radius),
            with: .color(NewspaperPalette.clipping)
        )
        context.stroke(
            Path(roundedRect: panel, cornerRadius: radius),
            with: .color(NewspaperPalette.ink.opacity(0.62)),
            style: StrokeStyle(lineWidth: max(0.75, size.height * 0.0014))
        )

        let pad = panel.width * 0.05
        let kickerSize = max(5, min(11, panel.height * 0.085))
        let kicker = NewspaperDeck.kickers[page % NewspaperDeck.kickers.count]
        let kickerText = context.resolve(
            Text(kicker)
                .font(AppTypography.interface(kickerSize, weight: .bold))
                .kerning(kickerSize * 0.08)
                .foregroundStyle(NewspaperPalette.red)
        )
        let kickerWidth = kickerText.measure(in: CGSize(width: 6000, height: 6000)).width
        let kickerY = panel.minY + panel.height * 0.14
        context.draw(kickerText, at: CGPoint(x: panel.midX, y: kickerY), anchor: .center)
        let gapX = max(4, panel.width * 0.02)
        let ruleWidth = max(0.5, panel.height * 0.004)
        let leftStart = panel.minX + pad
        let leftEnd = panel.midX - kickerWidth / 2 - gapX
        let rightStart = panel.midX + kickerWidth / 2 + gapX
        let rightEnd = panel.maxX - pad
        if leftEnd > leftStart + 4 {
            var line = Path()
            line.move(to: CGPoint(x: leftStart, y: kickerY))
            line.addLine(to: CGPoint(x: leftEnd, y: kickerY))
            context.stroke(
                line,
                with: .color(NewspaperPalette.ink.opacity(0.45)),
                style: StrokeStyle(lineWidth: ruleWidth)
            )
        }
        if rightEnd > rightStart + 4 {
            var line = Path()
            line.move(to: CGPoint(x: rightStart, y: kickerY))
            line.addLine(to: CGPoint(x: rightEnd, y: kickerY))
            context.stroke(
                line,
                with: .color(NewspaperPalette.ink.opacity(0.45)),
                style: StrokeStyle(lineWidth: ruleWidth)
            )
        }

        let words = frame.words
        guard !words.isEmpty else { return }
        let headlineTop = panel.minY + panel.height * 0.24
        let headlineBottom = panel.maxY - panel.height * 0.10
        let maxWidth = panel.width * 0.86
        let maxHeight = max(1, headlineBottom - headlineTop)
        let fontName = AppTypography.letterName

        func wordWidth(_ word: String, _ pointSize: CGFloat) -> CGFloat {
            let face = NSFont(name: fontName, size: pointSize)
                ?? NSFont.systemFont(ofSize: pointSize, weight: .bold)
            return (word as NSString).size(withAttributes: [.font: face]).width
        }
        func plan(for pointSize: CGFloat) -> (widths: [CGFloat], rows: [[Int]]) {
            let widths = words.map { wordWidth($0, pointSize) }
            return (
                widths,
                rowBreaks(widths: widths, maxWidth: maxWidth, spacing: pointSize * 0.20)
            )
        }

        var font = fittedFont(
            words: words,
            maxWidth: maxWidth,
            maxHeight: maxHeight,
            ceiling: min(maxHeight / 1.12, maxWidth / 3.2),
            floor: compact ? 8 : 14,
            lineHeight: 1.12,
            spacing: { $0 * 0.20 },
            width: { wordWidth($0, $1) }
        )
        var (widths, rows) = plan(for: font)
        var attempts = 0
        while (CGFloat(rows.count) * font * 1.12 > maxHeight
               || widths.contains(where: { $0 > maxWidth })),
              font > 4,
              attempts < 40 {
            font *= 0.92
            (widths, rows) = plan(for: font)
            attempts += 1
        }

        let spacing = font * 0.20
        let rowHeight = font * 1.12
        let centreY = (headlineTop + headlineBottom) / 2
        let startY = centreY - CGFloat(rows.count - 1) * rowHeight / 2
        let revealed = min(frame.revealedWordCount, words.count)
        var active = min(max(frame.activeWord, 0), words.count - 1)
        if active >= revealed { active = max(revealed - 1, 0) }
        let rightToLeft = LyricScript.direction(of: frame.line?.text ?? "") == .rightToLeft

        for (rowIndex, row) in rows.enumerated() {
            let y = startY + CGFloat(rowIndex) * rowHeight
            for place in rowPlacement(
                row,
                widths: widths,
                spacing: spacing,
                centreX: panel.midX,
                rightToLeft: rightToLeft
            ) {
                let lit = place.index < revealed
                if lit && place.index == active {
                    let band = CGRect(
                        x: place.x - widths[place.index] / 2 - font * 0.05,
                        y: y - font * 0.43,
                        width: widths[place.index] + font * 0.10,
                        height: font * 0.86
                    )
                    context.fill(
                        Path(roundedRect: band, cornerRadius: max(0.4, font * 0.06)),
                        with: .color(NewspaperPalette.marker.opacity(0.92))
                    )
                }
                let colour = lit
                    ? NewspaperPalette.ink
                    : NewspaperPalette.ink.opacity(0.22)
                let text = context.resolve(
                    Text(words[place.index])
                        .font(AppTypography.letters(font))
                        .foregroundStyle(colour)
                )
                context.draw(text, at: CGPoint(x: place.x, y: y), anchor: .center)
            }
        }
    }
}
