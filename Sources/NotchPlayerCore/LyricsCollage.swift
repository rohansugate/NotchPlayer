import AppKit
import SwiftUI

/// One word of the collage, laid out once. The slip's face, its place in the
/// album's palette and its tilt are seeded by its place in the song, so they stay
/// the same from frame to frame; the colours are taken from the palette on every
/// draw, so a new album or theme switch shows immediately.
private struct CollageTag {
    let word: String
    let font: Font
    /// Where the slip sits in the palette (0...1), or nil for bare ink.
    let paper: Double?
    let width: CGFloat
    let height: CGFloat
    let angle: Double
    let lift: CGFloat
}

/// One lyric line's slips, wrapped into rows of their own.
private struct CollageBlock {
    let rows: [[CollageTag]]
    let height: CGFloat
    /// The line reads right to left, so its slips fill each row from the
    /// right, the way the line is read.
    let rightToLeft: Bool
}

/// The sheet for one window of lines: a block per line, the close gap between
/// the slips of a row, the gap between rows and the wider one between lines.
private struct CollagePlan {
    let blocks: [CollageBlock]
    let gap: CGFloat
    let rowGap: CGFloat
    let lineGap: CGFloat
}

/// A bounded store of laid-out sheets, so the collage measures once per sheet
/// change instead of on every frame.
private struct CollagePlans {
    private var plans: [String: CollagePlan] = [:]
    private var order: [String] = []
    private static let limit = 3

    func plan(for key: String) -> CollagePlan? {
        plans[key]
    }

    mutating func store(_ plan: CollagePlan, for key: String) {
        plans[key] = plan
        order.append(key)
        if order.count > Self.limit {
            plans[order.removeFirst()] = nil
        }
    }
}

/// The stage's sheets and the card's are kept apart: the island opening or
/// closing changes the card's size on every frame, and must never evict the
/// stage's plan while it animates.
private enum CollageCache {
    static var stage = CollagePlans()
    static var card = CollagePlans()
}

/// The Collage measurements: the sung line cut biggest, the line before it
/// cut smaller, slips close together in a row and lines further apart, filling
/// most of the stage.
private enum CollageDeck {
    /// How much smaller the line before is cut than the sung line.
    static let neighbour: CGFloat = 0.45
    /// How many words of the line before join the sheet.
    static let reach = 2
    /// The gap between the slips of a row, between rows, and between lines,
    /// as fractions of the slip size.
    static let gap: CGFloat = 0.24
    static let rowGap: CGFloat = 0.3
    static let lineGap: CGFloat = 0.5
    /// The sheet's box, as fractions of the stage.
    static let width: CGFloat = 0.86
    static let height: CGFloat = 0.8
    /// The largest a very short sheet may grow; the biggest slip is about a
    /// third of the stage high.
    static let fill: CGFloat = 1.8
}

extension LyricsRenderer {
    /// One slip's source: where it sits in the lyrics, and how much smaller a
    /// line before is cut next to the sung one.
    struct CollageEntry {
        let line: Int
        let position: Int
        let word: String
        let scale: CGFloat
        /// The line reads right to left, so its slips fill each row from the
        /// right.
        let rightToLeft: Bool
    }

    // MARK: - Collage

    /// The Collage style: the line being sung torn into paper slips cut
    /// from the album cover, with the last words of the line before. The sheet
    /// grows one slip at a time, and the next line is not torn in until it is
    /// the line being sung.
    static func drawCollage(
        _ frame: LyricFrame,
        lines: [LyricLine],
        ink: Color,
        size: CGSize,
        papers: [Color],
        in context: inout GraphicsContext
    ) {
        let entries = collageEntries(of: frame, lines: lines)
        guard !entries.isEmpty, !papers.isEmpty else { return }

        let words = entries.map { entry in
            "\(entry.line)/\(entry.position)/\(entry.rightToLeft ? "r" : "l")/\(entry.word)"
        }
        let key = words.joined(separator: "\u{1F}")
            + "\u{1F}" + String(Int(size.width))
            + "\u{1F}" + String(Int(size.height))
        let compact = size.width < compactWidth

        let plan: CollagePlan
        if let cached = compact ? CollageCache.card.plan(for: key) : CollageCache.stage.plan(for: key) {
            plan = cached
        } else {
            let built = collagePlan(
                entries,
                base: size.height * (compact ? 0.2 : 0.16),
                maxWidth: size.width * CollageDeck.width,
                maxHeight: size.height * CollageDeck.height,
                in: context
            )
            if compact {
                CollageCache.card.store(built, for: key)
            } else {
                CollageCache.stage.store(built, for: key)
            }
            plan = built
        }

        let totalHeight = plan.blocks.reduce(0) { $0 + $1.height }
            + plan.lineGap * CGFloat(max(plan.blocks.count - 1, 0))
        var y = (size.height - totalHeight) / 2

        for block in plan.blocks {
            let tallest = block.rows.map { row in row.map(\.height).max() ?? 0 }
            var rowY = y

            for (rowIndex, row) in block.rows.enumerated() {
                let rowWidth = row.reduce(CGFloat(0)) { $0 + $1.width }
                    + plan.gap * CGFloat(max(row.count - 1, 0))
                var x = (size.width - rowWidth) / 2

                for tag in block.rightToLeft ? Array(row.reversed()) : row {
                    let centre = CGPoint(x: x + tag.width / 2, y: rowY + tallest[rowIndex] / 2 + tag.lift)
                    var layer = context
                    layer.translateBy(x: centre.x, y: centre.y)
                    layer.rotate(by: .degrees(tag.angle))

                    let sheet: Color? = tag.paper.map { position in
                        papers[Int(position * Double(papers.count)) % papers.count]
                    }
                    if let sheet {
                        let rect = CGRect(
                            x: -tag.width / 2,
                            y: -tag.height / 2,
                            width: tag.width,
                            height: tag.height
                        )
                        layer.fill(Path { $0.addRect(rect) }, with: .color(sheet))
                    }
                    let tagInk = sheet.map { NSColor($0).brightnessComponent > 0.55 ? Color.black : Color.white }
                    let text = context.resolve(Text(tag.word).font(tag.font).foregroundStyle(tagInk ?? ink))
                    layer.draw(text, at: .zero, anchor: .center)
                    x += tag.width + plan.gap
                }
                rowY += tallest[rowIndex] + plan.rowGap
            }
            y += block.height + plan.lineGap
        }
    }

    /// The words the sheet is cut from: the tail of the line before and the
    /// part of the sung line the clock has reached. Reading order keeps the
    /// sung line after its past, like a torn page.
    static func collageEntries(of frame: LyricFrame, lines: [LyricLine]) -> [CollageEntry] {
        guard lines.indices.contains(frame.index) else { return [] }
        var entries: [CollageEntry] = []

        // Each slip's direction comes from the line it belongs to, not from
        // the handful of words the line before contributes, so a mixed script
        // never flips a block the wrong way.
        func entry(_ line: Int, _ position: Int, _ word: String, _ scale: CGFloat) -> CollageEntry {
            CollageEntry(
                line: line,
                position: position,
                word: word,
                scale: scale,
                rightToLeft: LyricScript.direction(of: lines[line].text) == .rightToLeft
            )
        }

        if frame.index > 0 {
            let words = collageWords(of: lines[frame.index - 1])
            for (position, word) in words.enumerated() where position >= words.count - CollageDeck.reach {
                entries.append(entry(frame.index - 1, position, word, CollageDeck.neighbour))
            }
        }

        let words = collageWords(of: lines[frame.index])
        let revealed = min(frame.revealedWordCount, words.count)
        for (position, word) in words.prefix(revealed).enumerated() {
            entries.append(entry(frame.index, position, word, 1))
        }

        return entries
    }

    private static func collageWords(of line: LyricLine) -> [String] {
        LyricScript.words(of: line.text)
    }

    private static func collagePlan(
        _ entries: [CollageEntry],
        base: CGFloat,
        maxWidth: CGFloat,
        maxHeight: CGFloat,
        in context: GraphicsContext
    ) -> CollagePlan {
        // Find the largest sheet that fits the box. Scaling once and re-wrapping
        // can stop at a wide band, because a bigger font re-wraps the same
        // words into more rows, so bisect the font size instead, keeping the
        // widest slip inside the box too so a long word is cut to the stage
        // rather than past its edge.
        var low = base * 0.2
        var high = base * CollageDeck.fill
        var best: (font: CGFloat, blocks: [CollageBlock])?

        for _ in 0..<7 {
            let middle = (low + high) / 2
            let blocks = collageBlocks(entries, fontSize: middle, maxWidth: maxWidth, in: context)
            let height = collageHeight(blocks, lineGap: middle * CollageDeck.lineGap)
            if height <= maxHeight, collageWidest(blocks) <= maxWidth {
                low = middle
                best = (middle, blocks)
            } else {
                high = middle
            }
        }

        let fontSize = best?.font ?? low
        let blocks = best?.blocks ?? collageBlocks(
            entries,
            fontSize: fontSize,
            maxWidth: maxWidth,
            in: context
        )
        return CollagePlan(
            blocks: blocks,
            gap: fontSize * CollageDeck.gap,
            rowGap: fontSize * CollageDeck.rowGap,
            lineGap: fontSize * CollageDeck.lineGap
        )
    }

    private static func collageBlocks(
        _ entries: [CollageEntry],
        fontSize: CGFloat,
        maxWidth: CGFloat,
        in context: GraphicsContext
    ) -> [CollageBlock] {
        var blocks: [CollageBlock] = []
        var line = Int.min
        var rightToLeft = false
        var tags: [CollageTag] = []

        func flush() {
            guard !tags.isEmpty else { return }
            let gap = fontSize * CollageDeck.gap
            let rowGap = fontSize * CollageDeck.rowGap
            let rows = collageRows(tags, maxWidth: maxWidth, gap: gap)
            let height = rows.reduce(CGFloat(0)) { total, row in
                total + (row.map(\.height).max() ?? 0)
            }
            blocks.append(CollageBlock(
                rows: rows,
                height: height + rowGap * CGFloat(max(rows.count - 1, 0)),
                rightToLeft: rightToLeft
            ))
            tags = []
        }

        for entry in entries {
            if entry.line != line {
                flush()
                line = entry.line
                rightToLeft = entry.rightToLeft
            }
            tags.append(collageTag(entry, fontSize: fontSize, in: context))
        }
        flush()
        return blocks
    }

    private static func collageTag(
        _ entry: CollageEntry,
        fontSize: CGFloat,
        in context: GraphicsContext
    ) -> CollageTag {
        let seed = entry.line &* 1_000 &+ entry.position
        let jitter = 0.8 + 0.46 * noise(entry.word, seed, salt: 1)
        let size = fontSize * entry.scale * jitter
        let font: Font
        switch Int(noise(entry.word, seed, salt: 2) * 4) {
        case 0:
            font = .system(size: size, weight: .black).width(.condensed)
        case 1:
            font = .system(size: size, weight: .black, design: .rounded)
        case 2:
            font = .system(size: size, weight: .heavy, design: .default)
        default:
            font = .system(size: size, weight: .heavy).width(.compressed)
        }

        // A single letter on a slip of its own reads as a scrap of card rather
        // than paper, so the shortest words stay bare.
        let paper: Double? = entry.word.count > 1 && noise(entry.word, seed, salt: 3) > 0.5
            ? noise(entry.word, seed, salt: 4)
            : nil
        let resolved = context.resolve(Text(entry.word).font(font))
        let measured = resolved.measure(in: CGSize(width: 6000, height: 6000))

        return CollageTag(
            word: entry.word,
            font: font,
            paper: paper,
            width: measured.width + size * 0.34,
            height: measured.height + size * 0.24,
            angle: -4.5 + 9 * noise(entry.word, seed, salt: 5),
            lift: (noise(entry.word, seed, salt: 6) - 0.5) * size * 0.18
        )
    }

    private static func collageRows(_ tags: [CollageTag], maxWidth: CGFloat, gap: CGFloat) -> [[CollageTag]] {
        rowBreaks(widths: tags.map(\.width), maxWidth: maxWidth, spacing: gap)
            .map { row in row.map { tags[$0] } }
    }

    private static func collageHeight(_ blocks: [CollageBlock], lineGap: CGFloat) -> CGFloat {
        blocks.reduce(0) { $0 + $1.height } + lineGap * CGFloat(max(blocks.count - 1, 0))
    }

    private static func collageWidest(_ blocks: [CollageBlock]) -> CGFloat {
        blocks.reduce(0) { widest, block in
            block.rows.reduce(widest) { widest, row in
                max(widest, row.map(\.width).max() ?? 0)
            }
        }
    }

    /// A steady number in 0...1 for one word and one property, so the collage
    /// keeps the same slips from frame to frame instead of shuffling.
    private static func noise(_ word: String, _ seed: Int, salt: Int) -> Double {
        var value: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in word.utf8 {
            value ^= UInt64(byte)
            value = value &* 0x1000_0000_01b3
        }
        value ^= (UInt64(bitPattern: Int64(seed)) &* 0x9e37) &+ UInt64(salt)
        value = value &* 0x1000_0000_01b3
        return Double(value % 1000) / 999.0
    }
}
