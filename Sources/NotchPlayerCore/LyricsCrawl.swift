import AppKit
import SwiftUI

/// One word laid out on the crawl's flat text plane. The index is its place in
/// the lyric line, so the current word can be highlighted and future words can
/// stay off the screen without moving the words already there.
private struct CrawlWord {
    let index: Int
    let text: String
}

/// One visual row of the crawl. A lyric line may wrap into several of them.
private struct CrawlRow {
    let words: [CrawlWord]
    let widths: [CGFloat]
    let spacing: CGFloat
}

/// A lyric line on the plane, with the fade and emphasis it keeps while it is
/// on screen. The perspective is counted in visual rows, so a wrapped line can
/// never crowd the line before it.
private struct CrawlLine {
    let isCurrent: Bool
    let opacity: Double
    let rows: [CrawlRow]
    let font: CGFloat
    let rightToLeft: Bool
}

/// One size's crawl geometry. The font, width and row budget are used by the
/// layout, and the near point, shrink ratio and gap by the projection; keeping
/// them together stops one side from drifting away from the other.
private struct CrawlLayout {
    let base: CGFloat
    let maxWidth: CGFloat
    let maxLines: Int
    let maxRows: Int
    let nearY: CGFloat
    let ratio: CGFloat
    let nearGap: CGFloat

    init(size: CGSize) {
        let compact = size.width < LyricsRenderer.compactWidth
        base = compact
            ? min(size.width * 0.052, size.height * 0.105)
            : min(size.width * 0.034, size.height * 0.060)
        maxWidth = size.width * (compact ? 0.88 : 0.84)
        maxLines = compact ? 4 : 9
        maxRows = compact ? 7 : 13
        // Both surfaces sit with their text body around the middle of the
        // canvas rather than hanging off the bottom; the card's slightly lower
        // near point keeps its first row clear of the header.
        nearY = size.height * (compact ? 0.74 : 0.68)
        ratio = compact ? 0.86 : 0.88
        nearGap = size.height * (compact ? 0.13 : 0.072)
    }
}

/// A bounded cache of laid-out crawls. A line's words do not change while it is
/// on screen, so the measuring happens once rather than at every frame.
private enum CrawlCache {
    private static var plans: [String: [CrawlLine]] = [:]
    private static var order: [String] = []
    private static let limit = 3

    static func plan(for key: String) -> [CrawlLine]? {
        plans[key]
    }

    static func store(_ plan: [CrawlLine], for key: String) {
        plans[key] = plan
        order.append(key)
        while order.count > limit {
            plans[order.removeFirst()] = nil
        }
    }
}

extension LyricsRenderer {
    // MARK: - Crawl

    /// A deep-space text crawl: the sung line enters at the bottom and recedes
    /// toward a vanishing point as it is sung, with the lines just before it
    /// still hanging in the distance above. The words come in on the lyric
    /// clock; the motion comes from the line's own progress, so a paused song
    /// holds a frame rather than drifting.
    ///
    /// This is an original perspective treatment: no title, logo, music or
    /// still from any film is used.
    static func drawCrawl(
        _ frame: LyricFrame,
        lines: [LyricLine],
        ink: Color,
        background: Color,
        size: CGSize,
        in context: inout GraphicsContext
    ) {
        guard frame.index >= 0, frame.index < lines.count else { return }
        let plan = crawlPlan(at: frame.index, lines: lines, size: size)
        guard let plan else { return }

        let revealed = frame.revealedWordCount
        let active = revealed > 0
            ? min(frame.activeWord, revealed - 1)
            : -1
        let centreX = size.width / 2
        let totalRows = plan.reduce(0) { $0 + $1.rows.count }
        var rowIndex = 0

        for line in plan {
            let current = line.isCurrent

            for row in line.rows {
                // Every visual row has its own place on the perspective
                // ladder, so a wrapped line can never slide over the line
                // before it. The nearest row belongs to the sung line.
                let distance = totalRows - 1 - rowIndex
                let projection = crawlProjection(
                    distance: distance,
                    progress: frame.progress,
                    size: size
                )
                rowIndex += 1
                let font = line.font * projection.scale
                guard font > 0.5 else { continue }
                let places = rowPlacement(
                    Array(row.words.indices),
                    widths: row.widths,
                    spacing: row.spacing,
                    centreX: centreX,
                    rightToLeft: line.rightToLeft
                )
                for place in places {
                    let word = row.words[place.index]
                    if current && word.index >= revealed { continue }
                    let isActive = current && word.index == active
                    let alpha = isActive
                        ? 1.0
                        : (current ? 0.62 : line.opacity)
                    let x = centreX + (place.x - centreX) * projection.scale
                    let text = context.resolve(
                        Text(word.text)
                            .font(.system(size: font, weight: .bold, design: .serif))
                            .tracking(font * 0.035)
                            .foregroundStyle(ink.opacity(alpha))
                    )
                    let point = CGPoint(x: x, y: projection.y)
                    if isActive {
                        context.drawLayer { layer in
                            layer.addFilter(.blur(radius: max(1, font * 0.12)))
                            layer.opacity = 0.42
                            layer.draw(text, at: point, anchor: .center)
                        }
                    }
                    context.draw(text, at: point, anchor: .center)
                }
            }
        }

        // The far end of the crawl dissolves into the stage instead of ending
        // on a hard row of letters.
        let fadeHeight = size.height * 0.36
        let fadeRect = CGRect(x: 0, y: 0, width: size.width, height: fadeHeight)
        context.fill(
            Path(fadeRect),
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: background, location: 0),
                    .init(color: background.opacity(0.85), location: 0.45),
                    .init(color: background.opacity(0), location: 1)
                ]),
                startPoint: CGPoint(x: 0, y: 0),
                endPoint: CGPoint(x: 0, y: fadeHeight)
            )
        )
    }

    /// Where one row of the crawl sits on the screen. Both its height and the
    /// distance to the row before shrink by the same ratio, so a far row can
    /// never overlap its neighbour; the nearest row moves one whole step over
    /// its own line, so the next line begins exactly where this one finished.
    static func crawlProjection(
        distance: Int,
        progress: Double,
        size: CGSize
    ) -> (y: CGFloat, scale: CGFloat) {
        let layout = CrawlLayout(size: size)
        let depth = Double(max(distance, 0)) + min(max(progress, 0), 1)
        let scale = pow(layout.ratio, depth)
        let travelled = layout.nearGap * (1 - scale) / (1 - layout.ratio)
        return (layout.nearY - travelled, scale)
    }

    // MARK: - Layout

    /// The row counts the layout actually selects, nearest line last. This is
    /// internal for the selftest: the renderer's private plan is hard to
    /// regress against otherwise.
    static func crawlRowCounts(at index: Int, lines: [LyricLine], size: CGSize) -> [Int] {
        guard let plan = crawlPlan(at: index, lines: lines, size: size) else { return [] }
        return plan.map { $0.rows.count }
    }

    private static func crawlPlan(
        at index: Int,
        lines: [LyricLine],
        size: CGSize
    ) -> [CrawlLine]? {
        guard lines.indices.contains(index) else { return nil }
        // The plan can walk back past any number of blank lines, so key on the
        // whole history, not a fixed lookback that could miss a selected line.
        let signature = crawlSignature(lines[0...index])
        let key = "\(index)|\(Int(size.width))|\(Int(size.height))|\(signature)"
        if let cached = CrawlCache.plan(for: key) { return cached }

        guard let plan = buildCrawlPlan(at: index, lines: lines, size: size) else { return nil }
        CrawlCache.store(plan, for: key)
        return plan
    }

    /// FNV-1a over every line's UTF-8, with a separator between lines. It is
    /// stable for the life of the process and cheap enough to run per frame.
    private static func crawlSignature(_ lines: ArraySlice<LyricLine>) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for line in lines {
            for byte in line.text.utf8 {
                hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
            }
            hash = (hash ^ 0x1e) &* 0x0000_0100_0000_01b3
        }
        return hash
    }

    private static func buildCrawlPlan(
        at index: Int,
        lines: [LyricLine],
        size: CGSize
    ) -> [CrawlLine]? {
        let layout = CrawlLayout(size: size)
        var chosen: [(rows: [CrawlRow], font: CGFloat, rtl: Bool)] = []
        var rows = 0
        var lineIndex = index

        while lineIndex >= 0, chosen.count < layout.maxLines {
            guard let block = crawlBlock(
                for: lines[lineIndex].text,
                base: layout.base,
                maxWidth: layout.maxWidth,
                maxRows: layout.maxRows
            ) else {
                lineIndex -= 1
                continue
            }
            if lineIndex != index, rows + block.rows.count > layout.maxRows { break }
            chosen.append(block)
            rows += block.rows.count
            lineIndex -= 1
        }
        guard !chosen.isEmpty else { return nil }

        // `chosen` is nearest first. The painter reads farthest first; the
        // nearest line keeps full emphasis and the lines behind it fade with
        // distance.
        let ordered = chosen.enumerated().map { distance, block in
            CrawlLine(
                isCurrent: distance == 0,
                opacity: distance == 0
                    ? 1
                    : max(0.2, 0.56 - Double(distance) * 0.045),
                rows: block.rows,
                font: block.font,
                rightToLeft: block.rtl
            )
        }
        return ordered.reversed()
    }

    private static func crawlBlock(
        for text: String,
        base: CGFloat,
        maxWidth: CGFloat,
        maxRows: Int
    ) -> (rows: [CrawlRow], font: CGFloat, rtl: Bool)? {
        let words = LyricScript.words(of: text)
        guard !words.isEmpty else { return nil }
        let display = words.map { $0.uppercased() }
        let rightToLeft = LyricScript.direction(of: text) == .rightToLeft

        func widths(at font: CGFloat) -> [CGFloat] {
            let tracking = font * 0.035
            let face = crawlFace(font)
            return display.map { word in
                let measured = (word as NSString).size(withAttributes: [.font: face]).width
                return measured + tracking * CGFloat(max(word.count - 1, 0))
            }
        }

        var font = base
        var wordWidths = widths(at: font)
        // A single word too wide for the stage shrinks its whole line rather
        // than running off the side.
        if let widest = wordWidths.max(), widest > maxWidth {
            font *= maxWidth / widest
            wordWidths = widths(at: font)
        }
        var spacing = font * 0.45
        var rows = rowBreaks(
            widths: wordWidths,
            maxWidth: maxWidth,
            spacing: spacing
        )
        // A very long current line can wrap into more rows than the card has
        // room for. Give it a smaller face until it fits the row budget; the
        // previous lines are capped by the same budget when they are chosen.
        var attempts = 0
        while rows.count > maxRows, font > 0.5, attempts < 24 {
            font *= 0.85
            wordWidths = widths(at: font)
            spacing = font * 0.45
            rows = rowBreaks(
                widths: wordWidths,
                maxWidth: maxWidth,
                spacing: spacing
            )
            attempts += 1
        }
        let built = rows.map { indices -> CrawlRow in
            CrawlRow(
                words: indices.map { CrawlWord(index: $0, text: display[$0]) },
                widths: indices.map { wordWidths[$0] },
                spacing: spacing
            )
        }
        return (built, font, rightToLeft)
    }

    private static func crawlFace(_ size: CGFloat) -> NSFont {
        let bold = NSFont.systemFont(ofSize: size, weight: .bold)
        let descriptor = bold.fontDescriptor.withDesign(.serif) ?? bold.fontDescriptor
        return NSFont(descriptor: descriptor, size: size) ?? bold
    }
}
