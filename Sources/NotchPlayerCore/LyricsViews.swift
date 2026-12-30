import AppKit
import SwiftUI

enum LyricsRenderer {
    /// A canvas narrower than this is the island card, not a full screen.
    static let compactWidth: CGFloat = 520

    static func draw(
        frame: LyricFrame,
        lines: [LyricLine],
        in context: inout GraphicsContext,
        size: CGSize,
        style: LyricsStyle,
        theme: LyricsTheme,
        language: TerminalLanguage = .python,
        starsFont: StarsFont = .rounded,
        colors: AlbumPalette.AlbumColors,
        flowers: FlowersPalette?,
        clouds: CloudsSky? = nil,
        overAlbumArt: Bool = false,
        placeholder: String,
        trackTitle: String? = nil,
        trackArtist: String? = nil
    ) {
        let palette = flowers ?? FlowersPalette.themeDefault(theme)
        let arcade = style == .arcade
        let terminal = style == .terminal
        let newspaper = style == .newspaper
        let native = style == .native
        let ink: Color
        if arcade {
            ink = .white
        } else if terminal {
            ink = TerminalPalette.text
        } else if newspaper {
            ink = NewspaperPalette.ink
        } else if native {
            ink = NativePalette.ink
        } else {
            ink = flowers?.ink ?? clouds?.ink ?? theme.foreground
        }
        guard let line = frame.line else {
            let placeholderInk: Color
            if overAlbumArt {
                placeholderInk = .white.opacity(0.85)
            } else if arcade {
                placeholderInk = .white.opacity(0.82)
            } else if terminal {
                placeholderInk = TerminalPalette.text.opacity(0.55)
            } else if newspaper {
                placeholderInk = NewspaperPalette.ink.opacity(0.55)
            } else if native {
                placeholderInk = NativePalette.ink.opacity(0.55)
            } else if clouds != nil {
                placeholderInk = .white.opacity(0.95)
            } else {
                placeholderInk = ink.opacity(0.35)
            }
            drawPlaceholder(
                placeholder,
                ink: placeholderInk,
                halo: clouds?.rim,
                size: size,
                in: &context
            )
            return
        }

        switch style {
        case .lines:
            drawLines(frame, ink: ink, accent: colors.accent, size: size, in: &context)
        case .bigWords:
            drawBigWords(frame.revealedPrefix, line: line, ink: ink, size: size, in: &context)
        case .neonTitle:
            drawNeonTitle(
                frame, accent: colors.accent,
                theme: theme, size: size, in: &context
            )
        case .arcade:
            drawArcade(
                frame, accent: colors.accent,
                size: size, in: &context
            )
        case .terminal:
            drawTerminal(
                frame, lines: lines, language: language,
                drawsBackground: !overAlbumArt,
                size: size, in: &context
            )
        case .newspaper:
            drawNewspaper(
                frame, size: size, drawsPage: !overAlbumArt,
                in: &context
            )
        case .native:
            drawNative(
                frame, lines: lines, size: size, accent: colors.accent,
                trackTitle: trackTitle, trackArtist: trackArtist,
                in: &context
            )
        case .clouds:
            drawClouds(
                frame, accent: colors.accent,
                theme: theme, sky: clouds,
                size: size, in: &context
            )
        case .lens:
            drawLens(frame.revealedPrefix, ink: ink, size: size, in: &context)
        case .crawl:
            drawCrawl(
                frame, lines: lines, ink: ink,
                background: theme.background, size: size, in: &context
            )
        case .stars:
            drawStars(
                frame, line: line, ink: ink,
                accent: colors.accent,
                font: starsFont,
                size: size, in: &context
            )
        case .beacon:
            drawBeacon(frame.revealedPrefix, accent: colors.accent, size: size, in: &context)
        case .collage:
            drawCollage(frame, lines: lines, ink: ink, size: size, papers: colors.papers, in: &context)
        case .flowers:
            drawFlowers(frame.revealedPrefix, ink: ink, palette: palette, size: size, in: &context)
        }
    }

    /// Greedy line breaking. Exposed so the selftest can assert that a long line
    /// really is split inside the available width.
    static func rowBreaks(widths: [CGFloat], maxWidth: CGFloat, spacing: CGFloat) -> [[Int]] {
        var rows: [[Int]] = []
        var row: [Int] = []
        var used: CGFloat = 0

        for (index, width) in widths.enumerated() {
            let addition = row.isEmpty ? width : width + spacing
            if !row.isEmpty && used + addition > maxWidth {
                rows.append(row)
                row = [index]
                used = width
            } else {
                row.append(index)
                used += addition
            }
        }
        if !row.isEmpty { rows.append(row) }
        return rows
    }

    private static func drawPlaceholder(
        _ text: String,
        ink: Color,
        halo: Color? = nil,
        size: CGSize,
        in context: inout GraphicsContext
    ) {
        // A status line on the full-screen stage has to scale with the screen.
        let fontSize = max(20, min(44, size.height * 0.03))
        let font = AppTypography.interface(fontSize, weight: .medium)
        let point = CGPoint(x: size.width / 2, y: size.height / 2)
        // On the sky the placeholder is a white label with the sky's navy
        // halo: navy ink at 35% is about 1.4:1 there, and the sky gets too
        // light toward the horizon for plain white to stand on alone.
        if let halo {
            let edge = context.resolve(Text(text).font(font).foregroundStyle(halo))
            let reach = max(1, fontSize * 0.06)
            for dx in [-reach, 0, reach] {
                for dy in [-reach, 0, reach] where dx != 0 || dy != 0 {
                    context.draw(
                        edge,
                        at: CGPoint(x: point.x + dx, y: point.y + dy),
                        anchor: .center
                    )
                }
            }
        }
        let resolved = context.resolve(Text(text).font(font).foregroundStyle(ink))
        context.draw(resolved, at: point, anchor: .center)
    }

    // MARK: - Lines

    /// The line fills in one word at a time. Every word keeps its place in the
    /// finished line, so the layout never jumps as the song advances; the words
    /// that have not been reached yet are simply not drawn. The singing word is
    /// tinted from the cover, then joins the rest of the sung line.
    private static func drawLines(
        _ frame: LyricFrame,
        ink: Color,
        accent: Color,
        size: CGSize,
        in context: inout GraphicsContext
    ) {
        let words = frame.words
        let revealed = frame.revealedWordCount
        guard revealed > 0 else { return }

        let compact = size.width < compactWidth
        let maxWidth = size.width * (compact ? 0.86 : 0.88)
        let maxHeight = size.height * (compact ? 0.56 : 0.46)
        let font = lineFont(
            words: words,
            maxWidth: maxWidth,
            maxHeight: maxHeight,
            compact: compact
        )
        let spacing = font * 0.3

        let widths = words.map { lineWidth($0, at: font) }
        let rows = rowBreaks(widths: widths, maxWidth: maxWidth, spacing: spacing)
        let rowHeight = font * 1.2
        let startY = size.height * (compact ? 0.54 : 0.5)
            - CGFloat(rows.count - 1) * rowHeight / 2
        let rightToLeft = LyricScript.direction(of: frame.line?.text ?? "") == .rightToLeft
        let active = min(frame.activeWord, revealed - 1)
        let accentText = context.resolve(
            Text(words[active])
                .font(.system(size: font, weight: .semibold))
                .foregroundStyle(accent)
        )

        for (rowIndex, row) in rows.enumerated() {
            for place in rowPlacement(
                row,
                widths: widths,
                spacing: spacing,
                centreX: size.width / 2,
                rightToLeft: rightToLeft
            ) {
                guard place.index < revealed else { continue }
                let centre = CGPoint(x: place.x, y: startY + CGFloat(rowIndex) * rowHeight)
                if place.index == active {
                    glow(accentText, at: centre, radius: compact ? 3 : 7, in: &context)
                    context.draw(accentText, at: centre, anchor: .center)
                } else {
                    // Hidden words are never resolved: only the part of the
                    // line the song has reached is laid out for drawing.
                    let text = context.resolve(
                        Text(words[place.index])
                            .font(.system(size: font, weight: .semibold))
                            .foregroundStyle(ink)
                    )
                    context.drawLayer { layer in
                        // The active word is the only one at full ink; the
                        // rest of the reached line sits back so the default
                        // white-on-black or black-on-white still reads as a
                        // moving highlight.
                        layer.opacity = 0.6
                        layer.draw(text, at: centre, anchor: .center)
                    }
                }
            }
        }
    }

    /// The largest type that lets the whole line settle into the canvas, so a
    /// word appearing later never changes the size of the words already there.
    private static func lineFont(
        words: [String],
        maxWidth: CGFloat,
        maxHeight: CGFloat,
        compact: Bool
    ) -> CGFloat {
        fittedFont(
            words: words,
            maxWidth: maxWidth,
            maxHeight: maxHeight,
            ceiling: compact
                ? min(maxWidth / 5.5, maxHeight / 2.4)
                : min(maxWidth / 8, maxHeight / 3.4),
            floor: compact ? 9 : 15,
            lineHeight: 1.2,
            spacing: { $0 * 0.3 },
            width: lineWidth
        )
    }

    /// The measured-fit search shared by the line and title styles: the largest
    /// type that lets every word keep its place inside the width and height.
    static func fittedFont(
        words: [String],
        maxWidth: CGFloat,
        maxHeight: CGFloat,
        ceiling: CGFloat,
        floor: CGFloat,
        lineHeight: CGFloat,
        spacing: (CGFloat) -> CGFloat,
        width: (String, CGFloat) -> CGFloat
    ) -> CGFloat {
        let widestAtOne = words.map { width($0, 1) }.max() ?? 0

        func fits(_ size: CGFloat) -> Bool {
            let widths = words.map { width($0, size) }
            guard widths.allSatisfy({ $0 <= maxWidth }) else { return false }
            let rows = rowBreaks(
                widths: widths,
                maxWidth: maxWidth,
                spacing: spacing(size)
            )
            return CGFloat(rows.count) * size * lineHeight <= maxHeight
        }

        // A short binary search settles the size in a few measurements instead
        // of resolving every word again on each step of a shrink loop.
        if fits(ceiling) { return ceiling }
        var low = floor
        var high = ceiling
        for _ in 0..<8 {
            let middle = (low + high) / 2
            if fits(middle) { low = middle } else { high = middle }
        }

        // A single word wider than the canvas cannot wrap; keep it inside the
        // card by scaling it down, even if that goes under the usual floor.
        if widestAtOne > 0, widestAtOne * low > maxWidth {
            return maxWidth / widestAtOne
        }
        return low
    }

    /// Measured with Core Text rather than the graphics context: the line can
    /// try several sizes without resolving a single word, and hidden words
    /// never cost a layout.
    private static func lineWidth(_ word: String, at size: CGFloat) -> CGFloat {
        let font = NSFont.systemFont(ofSize: size, weight: .semibold)
        return (word as NSString).size(withAttributes: [.font: font]).width
    }

    /// Resolves a single word at the requested size, shrinking it only if it
    /// would run past the slot, and reports the size it ended up at.
    private static func fitted(
        _ text: String,
        size: CGFloat,
        weight: Font.Weight,
        italic: Bool,
        ink: Color,
        maxWidth: CGFloat,
        in context: GraphicsContext
    ) -> (text: GraphicsContext.ResolvedText, size: CGFloat) {
        func resolve(_ fontSize: CGFloat) -> GraphicsContext.ResolvedText {
            var value = Text(text)
                .font(.system(size: fontSize, weight: weight))
                .foregroundStyle(ink)
            if italic { value = value.italic() }
            return context.resolve(value)
        }

        var fontSize = size
        var resolved = resolve(fontSize)
        let measured = resolved.measure(in: CGSize(width: 6000, height: 6000)).width
        if measured > maxWidth {
            fontSize *= maxWidth / measured
            resolved = resolve(fontSize)
        }
        return (resolved, fontSize)
    }

    // MARK: - Big Words

    private static func drawBigWords(
        _ frame: LyricFrame,
        line: LyricLine,
        ink: Color,
        size: CGSize,
        in context: inout GraphicsContext
    ) {
        guard !frame.words.isEmpty else { return }
        let active = frame.activeWord
        let word = frame.words[active]

        // No fixed cap: the full-screen desktop has to scale with the screen.
        var big = min(size.width / 7.5, size.height / 2.1)
        var resolved = context.resolve(
            Text(word).font(.system(size: big, weight: .bold, design: .rounded)).foregroundStyle(ink)
        )
        let measured = resolved.measure(in: CGSize(width: 6000, height: 6000)).width
        if measured > size.width * 0.9 {
            big *= size.width * 0.9 / measured
            resolved = context.resolve(
                Text(word).font(.system(size: big, weight: .bold, design: .rounded)).foregroundStyle(ink)
            )
        }
        context.draw(resolved, at: CGPoint(x: size.width / 2, y: size.height * 0.42), anchor: .center)

        // The Dashboard preview is only 190 points tall. Its supporting
        // row gets a smaller face so four or five rows still fit under the
        // large word instead of clipping at the bottom edge.
        let short = size.height < 240
        let small = min(size.width / 30, short ? size.height / 14 : 26)
        let alphas = frame.words.enumerated().map { index, _ -> Double in
            if index == active { return 1.0 }
            return frame.wordProgress.indices.contains(index) && frame.wordProgress[index] > 0.99 ? 0.42 : 0.18
        }
        drawRow(
            words: frame.words,
            fontSize: small,
            weight: .medium,
            ink: ink,
            alphas: alphas,
            centre: CGPoint(x: size.width / 2, y: size.height * 0.82),
            spacing: small * 0.4,
            maxWidth: size.width * 0.92,
            rightToLeft: LyricScript.direction(of: line.text) == .rightToLeft,
            in: &context
        )
    }

    // MARK: - Stars

    /// The top of a star's sky as a fraction of the canvas, so a check can
    /// hold the card's constellation below the island's header.
    static func starSkyTop(compact: Bool) -> CGFloat {
        (compact ? StarsLayout.card : .stage).sky.minY
    }

    /// How much of its label size a line keeps: a long line gives up size
    /// rather than room, so every word keeps its label under its own star
    /// instead of the labels crowding each other off it.
    static func starLabelRoom(words: Int) -> Double {
        min(1, 9 / Double(max(words, 1)))
    }

    /// The size a line's labels are drawn at: capped, and shrunk by the room
    /// a long line needs, so a check measures the demo line at the very size
    /// the island draws it.
    static func starLabelSize(words: Int, size: CGSize) -> CGFloat {
        let layout = size.width < compactWidth ? StarsLayout.card : .stage
        let room = CGFloat(starLabelRoom(words: max(words, 1)))
        // The floor keeps a label readable on both sizes without throwing the
        // proportion away on a long line.
        let floor = max(7, size.height * 0.012)
        return max(floor, min(layout.labelCap, size.height * layout.label) * room)
    }

    /// Where a line's words sit in its constellation, in the canvas's own
    /// space: one point per word, in reading order, scattered through the
    /// whole sky from a seed read off the line, so the same line always draws
    /// the same shape. The height is stratified into one band per word and the
    /// bands are shuffled: even a five-word line reaches the top and bottom of
    /// the card instead of sitting on one wandering path. The shape depends
    /// only on the line, so it is cached rather than rebuilt every frame.
    static func starLayout(for text: String) -> [CGPoint] {
        if let cached = StarSkyCache.layouts[text] { return cached }
        let count = LyricScript.words(of: text).count
        guard count > 0 else { return [] }

        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        for scalar in text.unicodeScalars {
            seed = (seed &* 31) &+ UInt64(scalar.value)
        }
        func next() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double((seed >> 33) & 0xFFFF) / 65535
        }

        // A shuffled band per word: every line covers the full height without
        // becoming a diagonal, and the order stays seeded and repeatable.
        var bands = Array(0..<count)
        if count > 1 {
            for index in stride(from: count - 1, through: 1, by: -1) {
                let other = Int(next() * Double(index + 1))
                bands.swapAt(index, min(max(other, 0), index))
            }
        }

        let step = count > 1 ? 0.84 / Double(count - 1) : 0
        let floor = 0.07
        let ceiling = 0.88
        let band = (ceiling - floor) / Double(count)
        var points: [CGPoint] = []
        for index in 0..<count {
            // Each word keeps its slot in reading order; only a small fraction
            // of a slot is jittered, so adjacent stars never swap places.
            let jitterLimit = min(0.018, step * 0.18)
            let x = count > 1
                ? 0.08 + step * Double(index) + (next() - 0.5) * jitterLimit
                : 0.5
            let y = floor + (Double(bands[index]) + 0.12 + 0.76 * next()) * band
            points.append(
                CGPoint(x: min(max(x, 0.06), 0.94), y: min(max(y, 0.06), 0.9))
            )
        }
        // A line that reads right to left walks the other way, so its first
        // word is on the right and the song crosses the card leftwards.
        let laidOut = LyricScript.direction(of: text) == .rightToLeft
            ? points.map { CGPoint(x: 1 - $0.x, y: $0.y) }
            : points
        StarSkyCache.store(laidOut, for: text)
        return laidOut
    }

    /// The constellation's links in reading order plus the skipping chords and
    /// two long spars that make the sky read as a web rather than one path.
    /// Only links whose endpoints have both been reached are drawn.
    static func starEdges(count: Int) -> [(Int, Int)] {
        guard count > 1 else { return [] }
        var edges = (1..<count).map { ($0 - 1, $0) }
        if count >= 3 {
            for index in stride(from: 2, to: count, by: 3) {
                edges.append((index - 2, index))
            }
        }
        if count >= 5 {
            edges.append((0, count - 2))
            edges.append((1, count - 1))
        } else if count == 4 {
            // Four stars still get a closed web rather than a zigzag with one
            // stray chord.
            edges.append((0, 3))
            edges.append((1, 3))
        }
        return edges
    }

    /// A small bounded cache: a line's sky is fixed, and the canvas redraws
    /// it thirty times a second.
    private enum StarSkyCache {
        static var layouts: [String: [CGPoint]] = [:]
        static var order: [String] = []
        static let limit = 4

        static func store(_ points: [CGPoint], for text: String) {
            layouts[text] = points
            order.append(text)
            while order.count > limit {
                layouts[order.removeFirst()] = nil
            }
        }
    }

    /// The two ways the sky sits: the card in the island, and the full-screen
    /// stage. Values are fractions of the canvas, except the two caps.
    private struct StarsLayout {
        let sky: CGRect
        let radius: CGFloat
        let label: CGFloat
        let radiusCap: CGFloat
        let labelCap: CGFloat

        // The island draws its header (the style name and the DEMO tag) over
        // the lyrics, so the card's sky starts below it.
        static let card = StarsLayout(
            sky: CGRect(x: 0.02, y: 0.16, width: 0.96, height: 0.78),
            radius: 0.022,
            label: 0.05,
            radiusCap: 4.5,
            labelCap: 11
        )
        static let stage = StarsLayout(
            sky: CGRect(x: 0.02, y: 0.02, width: 0.96, height: 0.9),
            radius: 0.022,
            label: 0.036,
            radiusCap: 20,
            labelCap: 44
        )
    }

    /// The sky's canvas rectangle for one surface, used by the renderer and
    /// the clearance checks so both read one set of proportions.
    static func starSkyRect(for size: CGSize) -> CGRect {
        let layout = size.width < compactWidth ? StarsLayout.card : .stage
        return CGRect(
            x: size.width * layout.sky.minX,
            y: size.height * layout.sky.minY,
            width: size.width * layout.sky.width,
            height: size.height * layout.sky.height
        )
    }

    /// A star's radius on one surface, capped so the full-screen sky does not
    /// turn into a few enormous stars.
    static func starRadius(for size: CGSize) -> CGFloat {
        let layout = size.width < compactWidth ? StarsLayout.card : .stage
        return max(2, min(layout.radiusCap, size.height * layout.radius))
    }

    /// How far a star centre must stay from the edge for the active orbit and
    /// crosshair to fit. The outer crosshair is 5.13 radii long; the extra
    /// hair keeps the stroke inside too.
    static func starEdgeInset(for radius: CGFloat) -> CGFloat {
        radius * StarFocus.clearance
    }

    /// The geometry of the sung star's focus: one place for the ring, outer
    /// ring and crosshair, so the drawing, the edge margin and the label
    /// clearance cannot drift apart.
    private enum StarFocus {
        static let ring: CGFloat = 2.7
        static let outerRing: CGFloat = 1.55
        static let crosshair: CGFloat = 1.9
        /// The crosshair's tip plus a hair for its stroke.
        static let clearance: CGFloat = 5.4
        /// A quiet star's label keeps this far from the star itself.
        static let quietReach: CGFloat = 2.9
        /// A quiet star's box covers its halo and its label's first row.
        static let starBox: CGFloat = 1.7
    }

    /// The face for one Stars label under the picked font choice.
    private static func starLabelFont(
        _ choice: StarsFont,
        size: CGFloat,
        active: Bool
    ) -> Font {
        switch choice {
        case .rounded:
            return .system(size: size, weight: active ? .bold : .medium, design: .rounded)
        case .serif:
            return .system(size: size, weight: active ? .bold : .medium, design: .serif)
        case .playfair:
            return AppTypography.starsPlayfair(size, bold: active)
        }
    }

    private static func drawStars(
        _ frame: LyricFrame,
        line: LyricLine,
        ink: Color,
        accent: Color,
        font: StarsFont,
        size: CGSize,
        in context: inout GraphicsContext
    ) {
        // The card in the island and the full-screen stage are told apart by
        // width, like every other style here.
        let compact = size.width < compactWidth
        let sky = starLayout(for: line.text)
        let revealed = frame.revealedWordCount
        guard revealed > 0, !sky.isEmpty, sky.count == frame.words.count else { return }

        let area = starSkyRect(for: size)
        let radius = starRadius(for: size)
        // A long line gives up label size rather than room, so every word
        // keeps its label under its own star. The sung word is larger, as in
        // the reference, while the rest of the line stays quiet around it.
        let labelSize = starLabelSize(words: frame.words.count, size: size)
        let activeSize = starActiveLabelSize(labelSize, compact: compact)
        let active = min(frame.activeWord, revealed - 1)
        // The sky travels to the canvas edge, but a star holds itself far
        // enough inside it for the active orbit and crosshair to stay on the
        // canvas. The layout is for the whole line, so a star never moves
        // when its word arrives.
        let points = starPoints(sky, in: area, progress: frame.progress, radius: radius)
        let visiblePoints = Array(points.prefix(revealed))
        func lit(_ index: Int) -> Double {
            frame.wordProgress.indices.contains(index) ? frame.wordProgress[index] : 0
        }

                // The links come first, so every star sits on top of the sky. Both
        // ends have to be in the sky, which keeps the web growing with the
        // line rather than showing words that have not been sung. The links
        // take the accent tint, like the sung star, with a brighter base so
        // the web reads on a dark sky before any word lights it.
        for (from, to) in starEdges(count: frame.words.count) where to < revealed {
            let adjacent = to - from == 1
            var path = Path()
            path.move(to: points[from])
            path.addLine(to: points[to])
            let strength = adjacent ? 1.0 : 0.7
            let touched = from == active || to == active ? 0.12 : 0
            context.stroke(
                path,
                with: .color(accent.opacity((0.34 + 0.36 * lit(to) + touched) * strength)),
                lineWidth: compact ? 0.7 : 1.1
            )
        }

        // Every revealed label is resolved before the sky is drawn, so each
        // one can find a spot clear of the stars and of the others.
        let labels = frame.words.prefix(revealed).enumerated().map { index, word in
            context.resolve(
                Text(word)
                    .font(starLabelFont(
                        font,
                        size: index == active ? activeSize : labelSize,
                        active: index == active
                    ))
                    .foregroundStyle(
                        index == active
                            ? accent
                            : ink.opacity(0.3 + 0.25 * lit(index))
                    )
            )
        }
        let widths = labels.map {
            $0.measure(in: CGSize(width: 6000, height: 6000)).width / 2
        }
        let spots = starLabels(
            visiblePoints,
            widths: widths,
            size: size,
            radius: radius,
            labelSize: labelSize,
            ringed: active,
            largeIndex: active,
            largeSize: activeSize
        )

        for (index, point) in visiblePoints.enumerated() {
            let progress = lit(index)
            let singing = index == active
            let star = sparkle(
                centre: point,
                radius: singing ? radius * 1.5 : radius * (0.7 + 0.5 * progress)
            )
            if singing {
                // The sung star is the beacon of the sky: orbit rings and a
                // crosshair in the reference, a soft halo, then the star.
                let ringRadius = radius * StarFocus.ring
                for (scale, alpha) in [(1.0, 0.42), (StarFocus.outerRing, 0.18)] {
                    let ring = Path(ellipseIn: CGRect(
                        x: point.x - ringRadius * scale,
                        y: point.y - ringRadius * scale,
                        width: ringRadius * scale * 2,
                        height: ringRadius * scale * 2
                    ))
                    context.stroke(
                        ring,
                        with: .color(accent.opacity(alpha)),
                        lineWidth: compact ? 0.65 : 1.2
                    )
                }
                var cross = Path()
                cross.move(to: CGPoint(
                    x: point.x, y: point.y - ringRadius * StarFocus.crosshair
                ))
                cross.addLine(to: CGPoint(
                    x: point.x, y: point.y + ringRadius * StarFocus.crosshair
                ))
                cross.move(to: CGPoint(
                    x: point.x - ringRadius * StarFocus.crosshair, y: point.y
                ))
                cross.addLine(to: CGPoint(
                    x: point.x + ringRadius * StarFocus.crosshair, y: point.y
                ))
                context.stroke(
                    cross,
                    with: .color(accent.opacity(0.2)),
                    lineWidth: compact ? 0.55 : 1
                )
                context.drawLayer { layer in
                    layer.addFilter(.blur(radius: radius * 0.9))
                    layer.opacity = 0.55
                    layer.fill(star, with: .color(accent))
                }
            }
            context.fill(
                star,
                with: .color(singing ? accent : ink.opacity(0.3 + 0.3 * progress))
            )
        }

        // Every sung word is written under its own star; the one being sung is
        // larger and tinted, so the line reads at a glance.
        for (label, spot) in zip(labels, spots) {
            context.draw(label, at: spot, anchor: .center)
        }
    }

    /// The active word's display size. Kept here so the collision checks model
    /// the same larger label the renderer draws.
    static func starActiveLabelSize(_ labelSize: CGFloat, compact: Bool) -> CGFloat {
        labelSize * (compact ? 1.45 : 1.55)
    }

    /// The box a label occupies around its spot: the same box placement and
    /// clearance checks use, so a test cannot measure a different rectangle
    /// than the renderer draws.
    static func starLabelRect(
        at spot: CGPoint,
        halfWidth: CGFloat,
        height: CGFloat
    ) -> CGRect {
        CGRect(
            x: spot.x - halfWidth - height * 0.3,
            y: spot.y - height * 0.7,
            width: halfWidth * 2 + height * 0.6,
            height: height * 1.4
        )
    }

    /// Where a line's labels go: each sits under its own star, or a row lower,
    /// or above it, taking the first spot clear of every star's glow and every
    /// label already placed. Every word gets a spot, so a long line never
    /// loses a label even when its labels are crowded.
    ///
    /// A 404-point card cannot fit a 25-word line's labels at a legible size,
    /// so that one extreme keeps a couple of them touching: a format limit,
    /// not a placement fault.
    static func starLabels(
        _ points: [CGPoint],
        widths: [CGFloat],
        size: CGSize,
        radius: CGFloat,
        labelSize: CGFloat,
        ringed: Int? = nil,
        largeIndex: Int? = nil,
        largeSize: CGFloat? = nil
    ) -> [CGPoint] {
        labelPlacement(
            points,
            widths: widths,
            size: size,
            radius: radius,
            labelSize: labelSize,
            ringed: ringed,
            largeIndex: largeIndex,
            largeSize: largeSize
        ).spots
    }

    /// How many of a line's labels still land on a star or on another label:
    /// zero means every word found a clear spot of its own.
    static func starLabelClashes(
        _ points: [CGPoint],
        widths: [CGFloat],
        size: CGSize,
        radius: CGFloat,
        labelSize: CGFloat,
        ringed: Int? = nil,
        largeIndex: Int? = nil,
        largeSize: CGFloat? = nil
    ) -> Int {
        labelPlacement(
            points,
            widths: widths,
            size: size,
            radius: radius,
            labelSize: labelSize,
            ringed: ringed,
            largeIndex: largeIndex,
            largeSize: largeSize
        ).clashes
    }

    /// The label spots and the count that still crowd, so the renderer and the
    /// checks read one placement rule rather than two.
    private static func labelPlacement(
        _ points: [CGPoint],
        widths: [CGFloat],
        size: CGSize,
        radius: CGFloat,
        labelSize: CGFloat,
        ringed: Int?,
        largeIndex: Int?,
        largeSize: CGFloat?
    ) -> (spots: [CGPoint], clashes: Int) {
        // A star's box covers its halo. The box of the star the song is
        // singing covers its whole orbit and crosshair, so every label keeps
        // off the focus; the active label's own rows clear that same reach.
        let stars = points.enumerated().map { index, point in
            let reach = radius * (index == ringed ? StarFocus.clearance : StarFocus.starBox)
            return CGRect(
                x: point.x - reach,
                y: point.y - reach,
                width: reach * 2,
                height: reach * 2
            )
        }
        var placed: [CGRect] = []
        var spots: [CGPoint] = []
        var clashes = 0
        for (index, (point, half)) in zip(points, widths).enumerated() {
            let height = index == largeIndex ? (largeSize ?? labelSize) : labelSize
            let reach = radius * (index == ringed ? StarFocus.clearance : StarFocus.quietReach)
            let x = min(max(point.x, half + 4), size.width - half - 4)
            let below = point.y + reach + height * 0.8
            let above = point.y - reach - height * 0.8
            // Under its star the label tries a column of rows, slides either
            // way, and then the rows above it. The wider search matters most
            // for the larger sung label on a crowded card.
            var candidates = [CGPoint(x: x, y: below)]
            for row in 1...4 {
                candidates.append(CGPoint(x: x, y: below + height * 1.4 * CGFloat(row)))
            }
            let slide = height * 1.6
            for row in 0...3 {
                let y = below + height * 1.4 * CGFloat(row)
                candidates.append(CGPoint(x: x - slide, y: y))
                candidates.append(CGPoint(x: x + slide, y: y))
            }
            let far = height * 3.1
            for y in [below, below + height * 1.4] {
                candidates.append(CGPoint(x: x - far, y: y))
                candidates.append(CGPoint(x: x + far, y: y))
            }
            candidates.append(CGPoint(x: x, y: above))
            candidates.append(CGPoint(x: x, y: above - height * 1.4))
            let rects = candidates.map { spot in
                starLabelRect(at: spot, halfWidth: half, height: height)
            }
            // A spot clear of every star and every earlier label wins; when
            // none is clear the label takes the least crowded one instead of
            // sliding onto a star.
            var chosen = 0
            var fewest = Int.max
            for (index, rect) in rects.enumerated() {
                guard rect.minY >= 0, rect.maxY <= size.height,
                      rect.minX >= 0, rect.maxX <= size.width else { continue }
                let hits = stars.filter { $0.intersects(rect) }.count
                    + placed.filter { $0.intersects(rect) }.count
                if hits == 0 {
                    chosen = index
                    break
                }
                if hits < fewest {
                    fewest = hits
                    chosen = index
                }
            }
            let rect = rects[chosen]
            let hits = stars.filter { $0.intersects(rect) }.count
                + placed.filter { $0.intersects(rect) }.count
            if hits > 0 {
                clashes += 1
            }
            spots.append(candidates[chosen])
            placed.append(rect)
        }
        return (spots, clashes)
    }

    /// The sky's stars in the canvas: the layout's fractions spread over the
    /// area, each circling a little and all of them slowly travelling with the
    /// line's own clock, so the constellation goes everywhere over a line
    /// instead of standing still.
    static func starPoints(
        _ sky: [CGPoint],
        in area: CGRect,
        progress: Double,
        radius: CGFloat = 0
    ) -> [CGPoint] {
        let inset = starEdgeInset(for: radius)
        let lowX = area.minX + inset
        let highX = area.maxX - inset
        let lowY = area.minY + inset
        let highY = area.maxY - inset
        return sky.map { point in
            let angle = (point.y * 8 + progress) * .pi * 2
            let x = point.x + sin(angle) * Drift.swirlAcross
                + (progress - 0.5) * Drift.travelAcross
            let y = point.y + cos(angle) * Drift.swirlDown
                + (progress - 0.5) * Drift.travelDown
            let canvas = CGPoint(
                x: area.minX + min(max(x, 0), 1) * area.width,
                y: area.minY + min(max(y, 0), 1) * area.height
            )
            guard inset > 0, lowX < highX, lowY < highY else { return canvas }
            return CGPoint(
                x: min(max(canvas.x, lowX), highX),
                y: min(max(canvas.y, lowY), highY)
            )
        }
    }

    /// How far a star circles and how far the whole sky travels across a line,
    /// as fractions of the canvas.
    private enum Drift {
        static let swirlAcross = 0.015
        static let swirlDown = 0.06
        static let travelAcross = 0.12
        static let travelDown = 0.2
    }

    /// The one glowing word: the sung word held large and lit from the album's
    /// own colour, with the empty canvas above it on purpose.
    private static func drawBeacon(
        _ frame: LyricFrame,
        accent: Color,
        size: CGSize,
        in context: inout GraphicsContext
    ) {
        let compact = size.width < compactWidth
        guard frame.words.indices.contains(frame.activeWord) else { return }
        let word = frame.words[frame.activeWord]
        guard !word.isEmpty else { return }

        // The accent is already resolved for the surface's theme, so the
        // selected colour reaches the word itself rather than only its glow.
        let ink = accent
        let big = fitted(
            word,
            size: min(size.width / 7.5, size.height * (compact ? 0.2 : 0.22)),
            weight: .bold,
            italic: false,
            ink: ink,
            maxWidth: size.width * 0.8,
            in: context
        ).text
        let centre = CGPoint(x: size.width / 2, y: size.height * 0.66)
        glow(big, at: centre, radius: compact ? 6 : 14, in: &context)
        context.draw(big, at: centre, anchor: .center)
    }

    /// The soft lit copy that sits under a glowing word.
    private static func glow(
        _ text: GraphicsContext.ResolvedText,
        at centre: CGPoint,
        radius: CGFloat,
        in context: inout GraphicsContext
    ) {
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: radius))
            layer.opacity = 0.45
            layer.draw(text, at: centre, anchor: .center)
        }
    }

    /// A four-pointed star: the tips run out from the centre and the sides
    /// curve back in, so it reads as a star rather than a diamond.
    private static func sparkle(centre: CGPoint, radius: CGFloat) -> Path {
        let inner = radius * 0.24
        func at(_ angle: Double, _ length: CGFloat) -> CGPoint {
            CGPoint(
                x: centre.x + length * CGFloat(cos(angle)),
                y: centre.y + length * CGFloat(sin(angle))
            )
        }

        var path = Path()
        path.move(to: at(0, radius))
        for corner in 0..<4 {
            let next = (Double(corner) + 1) * .pi / 2
            path.addQuadCurve(to: at(next, radius), control: at(next - .pi / 4, inner))
        }
        path.closeSubpath()
        return path
    }

    // MARK: - Lens

    private static func drawLens(
        _ frame: LyricFrame,
        ink: Color,
        size: CGSize,
        in context: inout GraphicsContext
    ) {
        guard !frame.words.isEmpty else { return }
        let active = frame.activeWord
        // Blurred edge words need room to fade out inside the card.
        let compact = size.width < compactWidth
        // Keep the blurred edge words inside the short Dashboard preview as
        // well as the full stage; the blur itself needs a margin.
        let maxWidth = size.width * (size.height < 240 ? 0.8 : (compact ? 0.84 : 0.94))
        var base = compact
            ? min(size.width / 11, size.height / 3.8)
            : min(size.width / 17, size.height / 4.6)

        func layout(_ base: CGFloat) -> (widths: [CGFloat], texts: [GraphicsContext.ResolvedText], spacing: CGFloat) {
            var widths: [CGFloat] = []
            var texts: [GraphicsContext.ResolvedText] = []
            for (index, word) in frame.words.enumerated() {
                let distance = abs(index - active)
                let focus = exp(-Double(distance * distance) / 1.6)
                let fontSize = base * CGFloat(1 + 0.3 * focus)
                let text = context.resolve(
                    Text(word)
                        .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                        .foregroundStyle(ink)
                )
                widths.append(text.measure(in: CGSize(width: 6000, height: 6000)).width)
                texts.append(text)
            }
            return (widths, texts, base * 0.3)
        }

        var (widths, texts, spacing) = layout(base)
        var total = widths.reduce(0, +) + spacing * CGFloat(max(frame.words.count - 1, 0))
        if total > maxWidth, total > 0 {
            base *= maxWidth / total
            (widths, texts, spacing) = layout(base)
            total = widths.reduce(0, +) + spacing * CGFloat(max(frame.words.count - 1, 0))
        }

        let y = size.height * 0.52
        let rightToLeft = LyricScript.direction(of: frame.line?.text ?? "") == .rightToLeft

        for place in rowPlacement(
            Array(texts.indices),
            widths: widths,
            spacing: spacing,
            centreX: size.width / 2,
            rightToLeft: rightToLeft
        ) {
            let text = texts[place.index]
            let distance = abs(place.index - active)
            let focus = exp(-Double(distance * distance) / 1.6)
            let centre = CGPoint(x: place.x, y: y)

            if distance == 0 {
                // The current word is the only one at full strength.
                glow(text, at: centre, radius: 9, in: &context)
                context.draw(text, at: centre, anchor: .center)
            } else {
                context.drawLayer { layer in
                    if focus < 0.2 { layer.addFilter(.blur(radius: 2.6)) }
                    layer.opacity = 0.4 + 0.22 * focus
                    layer.draw(text, at: centre, anchor: .center)
                }
            }
        }
    }

    // MARK: - Row helper

    private static func layoutRow(
        _ words: [String],
        fontSize: CGFloat,
        weight: Font.Weight,
        ink: Color,
        in context: GraphicsContext
    ) -> (texts: [GraphicsContext.ResolvedText], widths: [CGFloat]) {
        let texts = words.map {
            context.resolve(
                Text($0)
                    .font(.system(size: fontSize, weight: weight, design: .rounded))
                    .foregroundStyle(ink)
            )
        }
        let widths = texts.map { $0.measure(in: CGSize(width: 6000, height: 6000)).width }
        return (texts, widths)
    }

    /// Where one row's words sit: left to right, or from the right for a line
    /// that reads that way, so its first word is the rightmost. Both row
    /// styles place their words through here, so a row has one order rather
    /// than two.
    static func rowPlacement(
        _ indices: [Int],
        widths: [CGFloat],
        spacing: CGFloat,
        centreX: CGFloat,
        rightToLeft: Bool
    ) -> [(index: Int, x: CGFloat)] {
        guard indices.allSatisfy({ widths.indices.contains($0) }) else { return [] }
        let total = indices.reduce(CGFloat(0)) { $0 + widths[$1] }
            + spacing * CGFloat(max(indices.count - 1, 0))
        var x = centreX - total / 2
        var places: [(index: Int, x: CGFloat)] = []
        for index in rightToLeft ? Array(indices.reversed()) : indices {
            places.append((index, x + widths[index] / 2))
            x += widths[index] + spacing
        }
        return places
    }

    private static func drawRow(
        words: [String],
        fontSize: CGFloat,
        weight: Font.Weight,
        ink: Color,
        alphas: [Double]?,
        centre: CGPoint,
        spacing: CGFloat,
        maxWidth: CGFloat,
        rightToLeft: Bool,
        in context: inout GraphicsContext
    ) {
        guard !words.isEmpty else { return }
        let (resolved, widths) = layoutRow(
            words, fontSize: fontSize, weight: weight, ink: ink, in: context
        )
        let rows = rowBreaks(widths: widths, maxWidth: maxWidth, spacing: spacing)
        let lineHeight = fontSize * 1.18
        let startY = centre.y - CGFloat(rows.count - 1) * lineHeight / 2

        for (rowIndex, row) in rows.enumerated() {
            for place in rowPlacement(
                row,
                widths: widths,
                spacing: spacing,
                centreX: centre.x,
                rightToLeft: rightToLeft
            ) {
                var layer = context
                if let alphas, alphas.indices.contains(place.index) {
                    layer.opacity = alphas[place.index]
                }
                layer.draw(
                    resolved[place.index],
                    at: CGPoint(x: place.x, y: startY + CGFloat(rowIndex) * lineHeight),
                    anchor: .center
                )
            }
        }
    }
}

/// The one Canvas host: the island card, the desktop stage and the Dashboard
/// preview all draw through here, with their own clock and pause rule.
/// The lines a surface draws: the song's own once the lookup has them, and the
/// sample's own while the demo runs, so the demo shows on the stage and in the
/// island the way it already did in the Dashboard preview.
@MainActor
func shownLines(_ lyrics: LyricsService, _ player: NowPlayingService) -> [LyricLine] {
    #if DEBUG
    // The packaged UI check pins a fixture through the environment so it can
    // inspect RTL and long text even when a real player is running.
    if ProcessInfo.processInfo.environment["NP_DEMO_FIXTURE"] != nil {
        return DemoLyrics.lines
    }
    #endif
    return lyrics.lines.isEmpty && player.isDemo ? DemoLyrics.lines : lyrics.lines
}

/// One surface's colours: the album's own, and — when Flowers is selected —
/// the garden paper and ink the style paints instead of the lyric theme. The
/// sung word's accent is resolved here too, so the island, the stage and the
/// settings preview cannot disagree about the selected colour.
@MainActor
struct LyricsLook {
    let colors: AlbumPalette.AlbumColors
    let flowers: FlowersPalette?
    /// The sky when Clouds is drawn on it; nil on the other styles and on
    /// Clouds' black or white stages.
    let clouds: CloudsSky?
    /// True when Arcade is selected. Its cabinet screen is painted by the
    /// surfaces, while this look still reports the screen's dark base and white
    /// ink for the visual matrix and for a single-colour fallback.
    let arcade: Bool
    /// True when Terminal is selected. Its dark screen is painted by the
    /// renderer, while this look reports the screen's ink for the surfaces
    /// that dress the card around it.
    let terminal: Bool
    /// True when Newspaper Match Cut is selected. It paints its own newsprint
    /// page, so the black and white lyric themes never show through.
    let newspaper: Bool
    /// True when Native Apps is selected. It paints its own dark board with
    /// chat bubbles and a now playing card, so the lyric themes never show.
    let native: Bool
    /// The desktop album-art background, when one is picked. It fills the
    /// desktop behind the words of every lyric style.
    let albumBackground: AlbumBackground?
    /// How soft the Custom album background is, in percent from 0 to 100.
    let albumBlur: Double
    /// The artwork that background paints. Nil falls back to the cover's
    /// sampled colours.
    let artwork: NSImage?
    /// The lyric theme the words are actually drawn on. An album background is
    /// dark, so its words use the black theme's white ink and bright accent.
    let stageTheme: LyricsTheme
    /// The one flat colour behind the words on a theme or garden stage. The
    /// sky is a gradient and the cabinet is a painted scene, so this reports
    /// their base colour; only a caller that needs a single colour (the visual
    /// matrix's own background) reads this.
    let flatBackground: Color
    let ink: Color

    /// What a surface paints behind the words: the sky's gradient, a garden
    /// paper or the lyric theme's flat colour. Arcade's cabinet is a view, not
    /// a shape style; its surfaces branch on `arcade` and paint `ArcadeScreen`.
    /// Album-art backgrounds are views too and are painted by `LyricsBackdrop`.
    var backdrop: AnyShapeStyle {
        clouds.map { AnyShapeStyle($0.gradient) } ?? AnyShapeStyle(flatBackground)
    }

    init(
        style: LyricsStyle,
        theme: LyricsTheme,
        backdrop: FlowersBackdrop,
        track: Track?,
        accent: LyricAccent = .theme,
        cloudsBackdrop: CloudsBackdrop = .theme,
        albumBackground: AlbumBackground? = nil,
        albumBlur: Double = 50
    ) {
        // An album background fills the desktop behind every style, so the
        // words and accent take the black theme's white ink and bright accent
        // whichever theme was last picked for the plain stage.
        let onAlbumArt = albumBackground != nil
        let stageTheme = onAlbumArt ? .black : theme
        let album = AlbumPalette.colors(for: track, theme: stageTheme)
        // Album art takes the place of the sky and the garden paper, so those
        // backdrops are not resolved while it is on.
        let sky = style.usesSky && cloudsBackdrop == .sky && !onAlbumArt
            ? CloudsSky.day
            : nil
        let isArcade = style == .arcade
        let isTerminal = style == .terminal
        let isNewspaper = style == .newspaper
        let isNative = style == .native
        let colors = AlbumPalette.AlbumColors(
            accent: accent.resolved(
                style: style,
                theme: stageTheme,
                album: album.accent,
                sky: sky
            ),
            papers: album.papers,
            cover: album.cover
        )
        let flowers = style == .flowers && !onAlbumArt
            ? FlowersPalette.resolved(backdrop, cover: colors.cover)
            : nil
        self.colors = colors
        self.flowers = flowers
        self.clouds = sky
        self.arcade = isArcade
        self.terminal = isTerminal
        self.newspaper = isNewspaper
        self.native = isNative
        self.albumBackground = albumBackground
        self.albumBlur = albumBlur.isFinite ? min(max(albumBlur, 0), 100) : 50
        self.artwork = track?.artwork
        self.stageTheme = stageTheme
        flatBackground = onAlbumArt
            ? Color.black
            : isArcade
                ? ArcadePalette.base
                : isTerminal
                    ? TerminalPalette.background
                    : isNewspaper
                        ? NewspaperPalette.paper
                        : isNative
                            ? NativePalette.background
                            : sky?.zenith ?? flowers?.background ?? stageTheme.background
        ink = onAlbumArt
            ? Color.white
            : isArcade
                ? .white
                : isTerminal
                    ? TerminalPalette.text
                    : isNewspaper
                        ? NewspaperPalette.ink
                        : isNative
                            ? NativePalette.ink
                            : sky?.ink ?? flowers?.ink ?? stageTheme.foreground
    }
}

struct LyricsCanvas: View {
    let lines: [LyricLine]
    let style: LyricsStyle
    let theme: LyricsTheme
    let colors: AlbumPalette.AlbumColors
    /// The garden's palette when the Flowers style is drawn; nil on the other
    /// styles, and on a direct render with no stored choice.
    var flowers: FlowersPalette? = nil
    /// The sky when Clouds sits on it; nil on every other style and stage.
    var clouds: CloudsSky? = nil
    /// The code language the Terminal style types in; every other style
    /// ignores it.
    var terminalLanguage: TerminalLanguage = .python
    /// The face the Stars labels take; every other style ignores it.
    var starsFont: StarsFont = .rounded
    /// The listener's shift on the lyric clock, applied here so every surface
    /// that draws a line — the island's page, the desktop stage and the
    /// settings preview — follows the same clock.
    var offset: Double = 0
    let position: (Date) -> Double
    var paused = false
    /// True when the canvas draws over the desktop album art: Terminal skips
    /// its dark screen and Newspaper Match Cut skips its page so the art shows.
    var overAlbumArt = false
    var placeholder = "No lyrics"
    /// The song the Native Apps card names; the other styles ignore them.
    var trackTitle: String? = nil
    var trackArtist: String? = nil
    var interval: Double = 1.0 / 30.0

    var body: some View {
        // Every style now reveals a word on its own clock, so none of them can
        // be painted like a still picture at a slower rate.
        TimelineView(.animation(minimumInterval: interval, paused: paused)) { timeline in
            let clock = LyricTiming.shifted(position(timeline.date), by: offset)
            let frame = LyricTiming.frame(at: clock, lines: lines)
            Canvas { context, size in
                var mutable = context
                LyricsRenderer.draw(
                    frame: frame,
                    lines: lines,
                    in: &mutable,
                    size: size,
                    style: style,
                    theme: theme,
                    language: terminalLanguage,
                    starsFont: starsFont,
                    colors: colors,
                    flowers: flowers,
                    clouds: clouds,
                    overAlbumArt: overAlbumArt,
                    placeholder: placeholder,
                    trackTitle: trackTitle,
                    trackArtist: trackArtist
                )
            }
        }
    }
}

/// The one backdrop for a lyric surface: the album art when the desktop art is
/// on, then the cabinet for Arcade, the sky's gradient for Clouds, the
/// newsprint page, and the flat paper for every other style.
struct LyricsBackdrop: View {
    let look: LyricsLook
    /// Allows a caller to hold the vinyl still while its surface is hidden or
    /// the song is paused.
    var paused = false

    var body: some View {
        if let album = look.albumBackground {
            AlbumArtBackdrop(
                style: album,
                artwork: look.artwork,
                colors: look.colors,
                blurPercent: look.albumBlur,
                paused: paused
            )
        } else if look.arcade {
            ArcadeScreen()
        } else if look.terminal {
            Rectangle().fill(TerminalPalette.background)
        } else if look.newspaper {
            NewspaperBackdrop()
        } else if look.native {
            Rectangle().fill(NativePalette.background)
        } else {
            Rectangle().fill(look.backdrop)
        }
    }
}

/// The album-art backgrounds: the cover itself, the same cover blurred, the
/// cover blurred by the listener's own amount, or a spinning vinyl record with
/// the cover as its label. A dark scrim sits over each one so white lyric
/// words stay readable on any sleeve.
struct AlbumArtBackdrop: View {
    let style: AlbumBackground
    let artwork: NSImage?
    let colors: AlbumPalette.AlbumColors
    /// The Custom blur amount, in percent from 0 to 100.
    var blurPercent: Double = 50
    var paused = false

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                switch style {
                case .cover:
                    coverFill(size: size)
                        .blur(radius: max(24, min(size.width, size.height) * 0.12))
                    coverArt(size: size)
                    scrim
                case .blur:
                    ZStack {
                        coverFill(size: size)
                        coverArt(size: size)
                    }
                    .compositingGroup()
                    .blur(radius: max(14, min(size.width, size.height) * 0.085))
                    scrim
                case .custom:
                    ZStack {
                        coverFill(size: size)
                        coverArt(size: size)
                    }
                    .compositingGroup()
                    .blur(radius: customBlur(size: size))
                    scrim
                case .vinyl:
                    vinylScene(size: size)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
        .accessibilityHidden(true)
    }

    /// The sleeve on the whole surface. It sits behind the fitted cover (and
    /// under the blur), so the space beside the square keeps the album's
    /// colours instead of showing a flat bar. The extra scale keeps a blur
    /// from fading to nothing at the screen edges.
    @ViewBuilder
    private func coverFill(size: CGSize) -> some View {
        if let artwork {
            Image(nsImage: artwork)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size.width, height: size.height)
                .clipped()
                .scaleEffect(1.25)
        } else {
            Rectangle().fill(coverGradient)
        }
    }

    /// The whole sleeve, scaled to fit the surface without cropping it. With
    /// no artwork it falls back to the cover's sampled colours, so the choice
    /// still reads as the album.
    @ViewBuilder
    private func coverArt(size: CGSize) -> some View {
        if let artwork {
            Image(nsImage: artwork)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: size.width, height: size.height)
        } else {
            Rectangle()
                .fill(coverGradient)
                .overlay(
                    Image(systemName: "music.note")
                        .font(.system(
                            size: max(18, min(size.width, size.height) * 0.22),
                            weight: .semibold
                        ))
                        .foregroundStyle(.white.opacity(0.18))
                )
        }
    }

    /// The Custom blur radius: the Blur preset's radius at 50%, sharp at 0%
    /// and twice the preset's radius at 100%.
    private func customBlur(size: CGSize) -> CGFloat {
        let percent = blurPercent.isFinite ? min(max(blurPercent, 0), 100) : 50
        return min(size.width, size.height) * 0.17 * (percent / 100)
    }

    private var coverGradient: LinearGradient {
        let base = colors.papers.isEmpty
            ? [Color(white: 0.2), Color(white: 0.05)]
            : colors.papers
        return LinearGradient(
            colors: base,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// The dark veil over the sleeve; stronger across the middle where the
    /// lyric words sit.
    private var scrim: some View {
        LinearGradient(
            stops: [
                .init(color: .black.opacity(0.34), location: 0),
                .init(color: .black.opacity(0.55), location: 0.5),
                .init(color: .black.opacity(0.44), location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    @ViewBuilder
    private func vinylScene(size: CGSize) -> some View {
        let side = max(0, min(size.width, size.height) * 0.94)
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: paused)) { timeline in
            let angle = paused
                ? 0
                : (timeline.date.timeIntervalSinceReferenceDate * 24)
                    .truncatingRemainder(dividingBy: 360)
            ZStack {
                Color(white: 0.045)
                RadialGradient(
                    colors: [
                        colors.accent.opacity(0.30),
                        colors.accent.opacity(0.08),
                        .clear
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: max(size.width, size.height) * 0.62
                )
                VinylDisc(
                    artwork: artwork,
                    coverGradient: coverGradient,
                    angle: angle
                )
                .frame(width: side, height: side)
                // A light veil keeps the words clear of the grooves.
                Color.black.opacity(0.26)
            }
            .frame(width: size.width, height: size.height)
        }
    }
}

/// One spinning record: grooves, a still sheen, and the sleeve clipped into
/// the centre label.
struct VinylDisc: View {
    let artwork: NSImage?
    let coverGradient: LinearGradient
    let angle: Double

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack {
                // The record body turns with its grooves and label.
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                stops: [
                                    .init(color: Color(white: 0.17), location: 0),
                                    .init(color: Color(white: 0.12), location: 0.5),
                                    .init(color: Color(white: 0.065), location: 0.9),
                                    .init(color: Color(white: 0.15), location: 1)
                                ],
                                center: .center,
                                startRadius: 0,
                                endRadius: side / 2
                            )
                        )
                    ForEach(0..<16, id: \.self) { index in
                        let fraction = 0.40 + CGFloat(index) * 0.036
                        Circle()
                            .strokeBorder(
                                Color.white.opacity(
                                    index.isMultiple(of: 2) ? 0.055 : 0.032
                                ),
                                lineWidth: max(0.5, side * 0.0016)
                            )
                            .frame(width: side * fraction, height: side * fraction)
                    }
                    label(diameter: side * 0.36)
                }
                .frame(width: side, height: side)
                .rotationEffect(.degrees(angle))

                // The sheen stays still, as light does, while the record turns.
                Circle()
                    .fill(
                        AngularGradient(
                            gradient: Gradient(stops: [
                                .init(color: .white.opacity(0), location: 0.0),
                                .init(color: .white.opacity(0.12), location: 0.18),
                                .init(color: .white.opacity(0), location: 0.36),
                                .init(color: .white.opacity(0.07), location: 0.68),
                                .init(color: .white.opacity(0), location: 0.86),
                                .init(color: .white.opacity(0), location: 1.0)
                            ]),
                            center: .center,
                            angle: .degrees(-30)
                        )
                    )
                    .blendMode(.screen)

                Circle()
                    .fill(Color(white: 0.035))
                    .frame(width: side * 0.034, height: side * 0.034)
                    .overlay(
                        Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5)
                    )
            }
            .frame(width: side, height: side)
            .shadow(color: .black.opacity(0.5), radius: side * 0.035, x: 0, y: side * 0.02)
        }
    }

    @ViewBuilder
    private func label(diameter: CGFloat) -> some View {
        Group {
            if let artwork {
                Image(nsImage: artwork)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Rectangle().fill(coverGradient)
            }
        }
        .frame(width: diameter, height: diameter)
        .clipShape(Circle())
        .overlay(
            Circle().strokeBorder(
                Color.black.opacity(0.65),
                lineWidth: max(1, diameter * 0.014)
            )
        )
        .overlay(
            Circle()
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.75)
                .padding(1.5)
        )
    }
}

struct LyricsPreview: View {
    @ObservedObject var player: NowPlayingService
    @ObservedObject var lyrics: LyricsService
    @ObservedObject var settings: AppSettings

    /// The preview follows the playing song when it has lyrics, so the album's
    /// own colours show; otherwise the sample keeps the look alive.
    private var live: Bool {
        !lyrics.lines.isEmpty
    }

    var body: some View {
        let paused = !settings.dashboardVisible
        let look = LyricsLook(
            style: settings.lyricsStyle,
            theme: settings.lyricsTheme,
            backdrop: settings.flowersBackdrop,
            track: player.track,
            accent: settings.lyricAccent,
            cloudsBackdrop: settings.cloudsBackdrop
        )
        return LyricsCanvas(
            lines: live ? lyrics.lines : DemoLyrics.lines,
            style: settings.lyricsStyle,
            theme: settings.lyricsTheme,
            colors: look.colors,
            flowers: look.flowers,
            clouds: look.clouds,
            terminalLanguage: settings.terminalLanguage,
            starsFont: settings.starsFont,
            offset: settings.lyricOffset,
            position: live
                ? { player.position(at: $0) }
                : {
                    paused
                        ? DemoLyrics.previewTime
                        : $0.timeIntervalSinceReferenceDate
                            .truncatingRemainder(dividingBy: DemoLyrics.duration)
                },
            paused: paused,
            trackTitle: player.track?.title,
            trackArtist: player.track?.artist,
            interval: 1.0 / 24.0
        )
        .background { LyricsBackdrop(look: look, paused: paused) }
        // The preview is the picker's own answer, so it names what it is
        // showing to VoiceOver.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lyric preview")
        .accessibilityValue(previewDescription)
    }

    /// What the preview is showing right now, including the sky, so a change
    /// in either picker is visible in one accessible value.
    private var previewDescription: String {
        if settings.lyricsStyle.usesSky, settings.cloudsBackdrop == .sky {
            return "\(settings.lyricsStyle.title) on the sky"
        }
        return settings.lyricsStyle.title
    }
}
