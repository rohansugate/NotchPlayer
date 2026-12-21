import SwiftUI

/// The Flowers style, after Type Garden: the line sits inside a garden rather
/// than above a row of stems. Vines loop around the words, roses cluster at
/// their edges, and a strand crosses in front of the type, so the flowers wrap
/// the words. The sung word opens its roses with its own progress. The garden's
/// paper and flowers come from `FlowersPalette`, not from the lyric theme.
enum Flowers {
    static func growth(index: Int, active: Int, progress: Double) -> Double {
        if index < active { return 1 }
        if index == active {
            let open = min(max(progress, 0), 1)
            return 0.35 + 0.65 * open
        }
        return 0.55
    }
}

/// The garden proportions of one surface, with the shared band and text policy
/// alongside. The card and the settings preview use `card`; the desktop stage
/// uses `stage`. Nothing in the drawing branches on the surface after this.
private struct FlowersLayout {
    let margins: (top: CGFloat, bottom: CGFloat)
    let spacing: CGFloat
    let longBand: (over: CGFloat, under: CGFloat)
    let frontLimit: Int
    let arcCount: Int
    /// `base + spread × seed` for a canopy's width and height.
    let canopy: (width: CGFloat, widthSpread: CGFloat, height: CGFloat, heightSpread: CGFloat)

    static let textHeight: CGFloat = 1.15
    static let textHalf: CGFloat = textHeight / 2
    static let rowPitch: CGFloat = 3.45
    static let shortOver: CGFloat = 1.15
    static let shortUnder: CGFloat = 0.95
    static let maxWidth: CGFloat = 0.88
    /// The settings preview is wide but short, so height picks the card too.
    static let compactHeight: CGFloat = 280
    static let minFont: CGFloat = 7
    static let minFittedFont: CGFloat = 4
    /// A title-like line is narrower than this fraction of the max width; it
    /// gets the tight band instead of tall canopies.
    static let shortLine: CGFloat = 0.7
    /// A sparse line gets extra clusters out at the frame's edges.
    static let sparseLine: CGFloat = 0.55

    static let card = FlowersLayout(
        margins: (20, 10), spacing: 0.34, longBand: (1.85, 1.75),
        frontLimit: 3, arcCount: 2, canopy: (1.1, 0.8, 0.9, 0.6)
    )
    static let stage = FlowersLayout(
        margins: (28, 24), spacing: 0.4, longBand: (2.45, 2.3),
        frontLimit: 4, arcCount: 3, canopy: (1.4, 1.0, 1.2, 0.9)
    )

    func band(short: Bool) -> (over: CGFloat, under: CGFloat) {
        short ? (Self.shortOver, Self.shortUnder) : longBand
    }
}

/// One line's words and the garden's room above and below them.
private struct FlowersPlan {
    let font: CGFloat
    let spacing: CGFloat
    let over: CGFloat
    let under: CGFloat
    let pitch: CGFloat
    let texts: [GraphicsContext.ResolvedText]
    let widths: [CGFloat]
    let rows: [[Int]]
    let height: CGFloat
    /// A title-like line gets the tighter band instead of tall canopies.
    let short: Bool

    var widest: CGFloat { widths.max() ?? 0 }
}

/// One laid-out row plus the scene values both layers read. The front reads a
/// subset of the scene; keeping one row value avoids a second parallel type.
private struct FlowersRow {
    let index: Int
    let places: [(index: Int, x: CGFloat)]
    let widths: [CGFloat]
    let centreY: CGFloat
    let font: CGFloat
    let active: Int
    let wordProgress: [Double]
    let lineWidth: CGFloat
    let boil: CGFloat
    let palette: FlowersPalette
    let layout: FlowersLayout
    let short: Bool
    let size: CGSize

    var textTop: CGFloat { centreY - font * FlowersLayout.textHalf }
    var textBottom: CGFloat { centreY + font * FlowersLayout.textHalf }
    var rowLeft: CGFloat {
        guard let first = places.first else { return 0 }
        return first.x - width(first.index) / 2
    }
    var rowRight: CGFloat {
        guard let last = places.last else { return 0 }
        return last.x + width(last.index) / 2
    }
    var gardenLeft: CGFloat { min(rowLeft, size.width * 0.1) }
    var gardenRight: CGFloat { max(rowRight, size.width * 0.9) }

    func width(_ index: Int) -> CGFloat { widths[index] }

    func growth(_ index: Int) -> Double {
        Flowers.growth(
            index: index,
            active: active,
            progress: wordProgress.indices.contains(index) ? wordProgress[index] : 0
        )
    }
}

extension LyricsRenderer {
    /// Draws the line as the centre of a garden. Each row is painted in three
    /// layers — garden behind, words, strands and flowers in front — so the
    /// type is woven into the garden rather than sitting on top of it.
    static func drawFlowers(
        _ frame: LyricFrame,
        ink: Color,
        palette: FlowersPalette,
        size: CGSize,
        in context: inout GraphicsContext
    ) {
        let words = frame.words
        guard !words.isEmpty else { return }

        let compact = size.width < compactWidth || size.height < FlowersLayout.compactHeight
        let layout = compact ? FlowersLayout.card : .stage
        let maxWidth = size.width * FlowersLayout.maxWidth
        let maxHeight = size.height - layout.margins.top - layout.margins.bottom

        func makePlan(_ font: CGFloat, _ context: GraphicsContext) -> FlowersPlan {
            flowersPlan(
                words: words, font: font, maxWidth: maxWidth, layout: layout, ink: ink, in: context
            )
        }

        // The fit loop decides the size: the garden above and below has to fit
        // the card as well as the words, and one unbreakable word sets the
        // width floor because wrapping cannot help it.
        var font = min(size.width / 8, size.height * 0.28)
        var plan = makePlan(font, context)
        while (plan.height > maxHeight || plan.widest > maxWidth), font > FlowersLayout.minFont {
            font *= 0.94
            plan = makePlan(font, context)
        }
        if plan.widest > maxWidth {
            font = max(font * maxWidth / plan.widest, FlowersLayout.minFittedFont)
            plan = makePlan(font, context)
        }

        let top = layout.margins.top + max(0, (maxHeight - plan.height) / 2)
        let active = min(max(frame.activeWord, 0), words.count - 1)
        let rightToLeft = LyricScript.direction(of: frame.line?.text ?? "") == .rightToLeft
        let lineWidth = max(0.9, plan.font * 0.045)
        let boil = sin(frame.progress * 27) * plan.font * 0.014

        let rowLayouts = plan.rows.enumerated().map { rowIndex, row in
            FlowersRow(
                index: rowIndex,
                places: rowPlacement(
                    row,
                    widths: plan.widths,
                    spacing: plan.spacing,
                    centreX: size.width / 2,
                    rightToLeft: rightToLeft
                ),
                widths: plan.widths,
                centreY: top + plan.over + plan.font * FlowersLayout.textHalf
                    + CGFloat(rowIndex) * plan.pitch,
                font: plan.font,
                active: active,
                wordProgress: frame.wordProgress,
                lineWidth: lineWidth,
                boil: boil,
                palette: palette,
                layout: layout,
                short: plan.short,
                size: size
            )
        }

        // Every garden first, then the whole lyric, then the front strands: a
        // lower row's garden can never paint over the line above it.
        for row in rowLayouts {
            drawGarden(row, in: &context)
        }
        for row in rowLayouts {
            for place in row.places {
                let alpha: Double = place.index == active
                    ? 1
                    : place.index < active ? 0.96 : 0.9
                context.drawLayer { layer in
                    layer.opacity = alpha
                    layer.draw(
                        plan.texts[place.index],
                        at: CGPoint(x: place.x, y: row.centreY),
                        anchor: .center
                    )
                }
            }
        }
        for row in rowLayouts {
            drawFront(row, in: &context)
        }
    }

    private static func flowersPlan(
        words: [String],
        font: CGFloat,
        maxWidth: CGFloat,
        layout: FlowersLayout,
        ink: Color,
        in context: GraphicsContext
    ) -> FlowersPlan {
        let texts = words.map {
            context.resolve(
                Text($0)
                    .font(AppTypography.letters(font))
                    .foregroundStyle(ink)
            )
        }
        let widths = texts.map { $0.measure(in: CGSize(width: 10_000, height: 10_000)).width }
        let spacing = font * layout.spacing
        let rows = rowBreaks(widths: widths, maxWidth: maxWidth, spacing: spacing)
        let rowWidth = rows.first.map { row in
            row.reduce(CGFloat(0)) { $0 + widths[$1] }
                + spacing * CGFloat(max(row.count - 1, 0))
        } ?? 0
        let short = rows.count == 1 && rowWidth < maxWidth * FlowersLayout.shortLine
        let band = layout.band(short: short)
        let over = font * band.over
        let under = font * band.under
        // Rows sit close enough for their gardens to meet: the space between
        // two lines is theirs to share, not a black band to keep empty.
        let pitch = font * FlowersLayout.rowPitch
        let height = over + font * FlowersLayout.textHeight + under
            + CGFloat(max(rows.count - 1, 0)) * pitch
        return FlowersPlan(
            font: font, spacing: spacing, over: over, under: under, pitch: pitch,
            texts: texts, widths: widths, rows: rows, height: height, short: short
        )
    }

    /// The garden behind one row, in its four ordered sections.
    private static func drawGarden(_ row: FlowersRow, in context: inout GraphicsContext) {
        guard !row.places.isEmpty else { return }
        drawRowVines(row, in: &context)
        drawCanopies(row, in: &context)
        drawWordGarden(row, in: &context)
        drawEdgeClusters(row, in: &context)
    }

    /// The two vines that run the length of the line, above and below it.
    private static func drawRowVines(_ row: FlowersRow, in context: inout GraphicsContext) {
        let font = row.font
        for level in 0..<2 {
            let baseY = level == 0
                ? row.textTop - font * (row.short ? 0.55 : 0.95)
                : row.textBottom + font * (row.short ? 0.5 : 0.9)
            let margin = font * 0.55
            let span = row.gardenRight - row.gardenLeft + margin * 2
            let steps = max(6, min(13, Int(span / (font * 0.52))))
            var points: [CGPoint] = []
            for step in 0...steps {
                let fraction = Double(step) / Double(steps)
                let x = row.gardenLeft - margin + span * CGFloat(fraction)
                let wobble = (germ(row.index, step, 7 + level) - 0.5) * font * 0.55
                points.append(CGPoint(x: x, y: baseY + wobble + row.boil))
            }
            vine(points, lineWidth: row.lineWidth, palette: row.palette, in: &context)

            for step in stride(from: 1, to: points.count - 1, by: 2) {
                let point = points[step]
                let up = level == 0 ? -1.0 : 1.0
                let angle = (up * .pi / 2) + (germ(row.index, step, 19 + level) - 0.5) * 1.4
                leaf(
                    from: point,
                    angle: angle,
                    length: font * (0.42 + 0.14 * germ(row.index, step, 23 + level)),
                    width: font * (0.19 + 0.05 * germ(row.index, step, 29 + level)),
                    palette: row.palette,
                    in: &context
                )
                if step % 3 == 1 {
                    tendril(
                        from: point,
                        angle: angle + .pi,
                        radius: font * 0.16,
                        palette: row.palette,
                        lineWidth: row.lineWidth * 0.7,
                        in: &context
                    )
                }
            }
        }
    }

    /// Canopy arcs lift the garden high above (and below) the line. A title
    /// has no room for them; its height goes to the word instead.
    private static func drawCanopies(_ row: FlowersRow, in context: inout GraphicsContext) {
        let font = row.font
        let canopy = row.layout.canopy
        let arcCount = row.short ? 0 : row.layout.arcCount
        for arc in 0..<arcCount {
            let seed = germ(row.index, arc, 81)
            let fraction = min(
                max((Double(arc) + 0.5) / Double(arcCount) + (seed - 0.5) * 0.2, 0.04),
                0.96
            )
            let x = row.gardenLeft + (row.gardenRight - row.gardenLeft) * CGFloat(fraction)
            let width = font * (canopy.width + canopy.widthSpread * CGFloat(seed))
            let height = font * (canopy.height + canopy.heightSpread * CGFloat(germ(row.index, arc, 83)))
            let above = (arc + Int(germ(row.index, arc, 87) * 2)) % 2 == 0
            let baseY = above ? row.textTop - font * 0.45 : row.textBottom + font * 0.4
            let direction: CGFloat = above ? -1 : 1
            let start = CGPoint(x: x - width / 2, y: baseY + row.boil)
            let end = CGPoint(x: x + width / 2, y: baseY + direction * height * 0.1 + row.boil)
            let peak = CGPoint(x: x, y: baseY + direction * height)
            let control1 = CGPoint(x: x - width * 0.3, y: peak.y)
            let control2 = CGPoint(x: x + width * 0.3, y: peak.y)
            var arch = Path()
            arch.move(to: start)
            arch.addCurve(to: end, control1: control1, control2: control2)
            context.stroke(
                arch,
                with: .color(row.palette.stem),
                style: StrokeStyle(lineWidth: row.lineWidth * 0.9, lineCap: .round)
            )
            let lift = above ? -1.6 : 1.6
            let leaves = [
                (point: cubicPoint(start, control1, control2, end, 0.28),
                 offset: -0.5, length: 0.44, width: 0.2),
                (point: cubicPoint(start, control1, control2, end, 0.7),
                 offset: 0.5, length: 0.4, width: 0.18)
            ]
            for leafSpec in leaves {
                leaf(
                    from: leafSpec.point,
                    angle: lift + leafSpec.offset,
                    length: font * leafSpec.length,
                    width: font * leafSpec.width,
                    palette: row.palette,
                    in: &context
                )
            }
            if germ(row.index, arc, 89) > 0.3 {
                rose(
                    at: peak,
                    radius: font * (0.2 + 0.09 * seed),
                    open: 0.9,
                    turn: seed * 6.28,
                    palette: row.palette,
                    in: &context
                )
            }
            tendril(
                from: end,
                angle: atan2(Double(end.y - control2.y), Double(end.x - control2.x)),
                radius: font * 0.15,
                palette: row.palette,
                lineWidth: row.lineWidth * 0.7,
                in: &context
            )
        }
    }

    /// A vine loops around each word, never across its letters, and clusters
    /// of roses grow at its edges.
    private static func drawWordGarden(_ row: FlowersRow, in context: inout GraphicsContext) {
        let font = row.font
        let centreY = row.centreY
        let textTop = row.textTop
        let textBottom = row.textBottom

        for place in row.places {
            let width = row.width(place.index)
            let left = place.x - width / 2
            let growth = row.growth(place.index)
            let seed = germ(row.index, place.index, 31)

            // One wrapping vine per word: a full loop, an open C, or a small
            // loop around one end. The variation avoids a row of hoops.
            let variant = Int(germ(row.index, place.index, 91) * 3)
            let loop: (centre: CGPoint, rx: CGFloat, ry: CGFloat, turns: Double)
            switch variant {
            case 0:
                loop = (CGPoint(x: place.x, y: centreY), width / 2 + font * 0.36, font * 0.8, 1.2)
            case 1:
                loop = (CGPoint(x: place.x, y: centreY), width / 2 + font * 0.26, font * 0.7, 0.7)
            default:
                let end = (germ(row.index, place.index, 93) > 0.5 ? -1.0 : 1.0) * width * 0.3
                loop = (CGPoint(x: place.x + end, y: centreY), font * 0.42, font * 0.48, 1.25)
            }
            let points = orbitPoints(
                centre: loop.centre,
                rx: loop.rx,
                ry: loop.ry,
                phase: seed * 6.28,
                turns: loop.turns
            )
            vine(points, lineWidth: row.lineWidth, palette: row.palette, in: &context)
            for leafIndex in 0..<2 {
                let angle = seed * 6.28 + Double(leafIndex) * 2.5 + 0.6
                let point = CGPoint(
                    x: place.x + CGFloat(cos(angle)) * (width / 2 + font * 0.3),
                    y: centreY + CGFloat(sin(angle)) * font * 0.74
                )
                leaf(
                    from: point,
                    angle: angle + (leafIndex == 0 ? 0.7 : -0.7),
                    length: font * (0.4 + 0.08 * germ(row.index, place.index + leafIndex, 37)),
                    width: font * 0.18,
                    palette: row.palette,
                    in: &context
                )
            }
            if let lastPoint = points.last {
                let before = points[max(points.count - 2, 0)]
                tendril(
                    from: lastPoint,
                    angle: atan2(
                        Double(lastPoint.y - before.y),
                        Double(lastPoint.x - before.x)
                    ),
                    radius: font * 0.15,
                    palette: row.palette,
                    lineWidth: row.lineWidth * 0.75,
                    in: &context
                )
            }

            let top = germ(row.index, place.index, 95) > 0.5
            let base = font * (0.42 + 0.2 * germ(row.index, place.index, 97))
            let mainCentre = top
                ? CGPoint(x: left + width * 0.22, y: textTop - font * 0.6 + row.boil)
                : CGPoint(x: left + width * 0.78, y: textBottom + font * 0.56 - row.boil)
            roseCluster(
                at: mainCentre,
                base: base,
                growth: growth,
                seed: germ(row.index, place.index, 41),
                palette: row.palette,
                in: &context
            )
            if germ(row.index, place.index, 99) > 0.4 {
                let otherCentre = top
                    ? CGPoint(x: left + width * 0.78, y: textBottom + font * 0.5)
                    : CGPoint(x: left + width * 0.22, y: textTop - font * 0.52)
                roseCluster(
                    at: otherCentre,
                    base: base * 0.7,
                    growth: growth,
                    seed: germ(row.index, place.index, 43),
                    palette: row.palette,
                    in: &context
                )
            }
        }
    }

    /// A title's crown and frame clusters, and a cluster at each end of a line,
    /// so the garden runs past the last word.
    private static func drawEdgeClusters(_ row: FlowersRow, in context: inout GraphicsContext) {
        let font = row.font
        let textTop = row.textTop
        let textBottom = row.textBottom
        if row.short {
            roseCluster(
                at: CGPoint(x: (row.rowLeft + row.rowRight) / 2, y: textTop - font * 0.5),
                base: font * 0.45,
                growth: 0.9,
                seed: germ(row.index, 11, 79),
                palette: row.palette,
                in: &context
            )
        }
        if row.rowRight - row.rowLeft < row.size.width * FlowersLayout.sparseLine {
            for filler in 0..<2 {
                let above = filler == 0
                roseCluster(
                    at: CGPoint(
                        x: row.size.width * (above ? 0.29 : 0.71),
                        y: above ? textTop - font * 0.55 : textBottom + font * 0.52
                    ),
                    base: font * (above ? 0.4 : 0.34),
                    growth: 0.9,
                    seed: germ(row.index, 3 + filler, 75),
                    palette: row.palette,
                    in: &context
                )
            }
        }
        for end in [
            (index: 1, x: row.gardenLeft + font * 0.05, y: textTop - font * 0.3, base: 0.38, salt: 71),
            (index: 2, x: row.gardenRight - font * 0.05, y: textBottom + font * 0.3, base: 0.34, salt: 73)
        ] {
            roseCluster(
                at: CGPoint(x: end.x, y: end.y),
                base: font * end.base,
                growth: 1,
                seed: germ(row.index, end.index, end.salt),
                palette: row.palette,
                in: &context
            )
        }
    }

    /// The strands and flowers in front of the type, on a random subset of
    /// words; a line that filters all of them out falls back to its first.
    private static func drawFront(_ row: FlowersRow, in context: inout GraphicsContext) {
        let font = row.font
        let centreY = row.centreY
        let textTop = row.textTop
        let textBottom = row.textBottom
        var candidates = row.places.filter { germ(row.index, $0.index, 61) > 0.35 }
        if candidates.isEmpty, let first = row.places.first {
            candidates = [first]
        }

        for place in candidates.prefix(row.layout.frontLimit) {
            let width = row.width(place.index)
            let left = place.x - width / 2
            let seed = germ(row.index, place.index, 67)
            let isActive = place.index == row.active
            let growth = row.growth(place.index)
            let strand = [
                CGPoint(x: left + width * 0.02, y: textBottom + font * 0.55),
                CGPoint(x: left + width * 0.38, y: centreY + font * 0.06),
                CGPoint(x: left + width * 0.78, y: textTop - font * 0.1),
                CGPoint(x: left + width * 1.02, y: textTop - font * 0.35 + row.boil)
            ]
            vine(
                strand,
                lineWidth: row.lineWidth * 1.05,
                leaves: [
                    (1, -0.6 + seed, font * 0.34, font * 0.16),
                    (2, .pi - 0.4 + seed, font * 0.28, font * 0.13)
                ],
                palette: row.palette,
                in: &context
            )
            rose(
                at: CGPoint(x: strand[2].x + font * 0.12, y: textTop + font * 0.04),
                radius: font * ((isActive ? 0.23 : 0.28) + 0.06 * growth),
                open: max(growth, 0.85),
                turn: seed * 6.28,
                palette: row.palette,
                in: &context
            )
            rose(
                at: CGPoint(x: strand[0].x + font * 0.05, y: textBottom + font * 0.02),
                radius: font * (isActive ? 0.15 : 0.18),
                open: max(growth, 0.8),
                turn: seed * 4.1,
                palette: row.palette,
                in: &context
            )
        }
    }

    /// One smooth blue vine, with optional leaves seeded off it.
    private static func vine(
        _ points: [CGPoint],
        lineWidth: CGFloat,
        leaves: [(index: Int, angle: Double, length: CGFloat, width: CGFloat)] = [],
        palette: FlowersPalette,
        in context: inout GraphicsContext
    ) {
        context.stroke(
            smoothPath(points),
            with: .color(palette.stem),
            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
        )
        for spec in leaves {
            leaf(
                from: points[spec.index],
                angle: spec.angle,
                length: spec.length,
                width: spec.width,
                palette: palette,
                in: &context
            )
        }
    }

    /// A few roses grown together: one large bloom with smaller ones
    /// overlapping it, so a cluster reads as a bush rather than one flower.
    private static func roseCluster(
        at centre: CGPoint,
        base: CGFloat,
        growth: Double,
        seed: Double,
        palette: FlowersPalette,
        in context: inout GraphicsContext
    ) {
        let count = base > 6 ? 3 : 2
        for index in 0..<count {
            let angle = seed * 6.28 + Double(index) * 2.1
            let distance = base * (index == 0 ? 0 : 0.72)
            let point = polar(centre, angle: angle, radius: distance)
            let radius = base
                * (index == 0 ? 1.0 : 0.62 - 0.08 * Double(index))
                * (0.8 + 0.2 * growth)
            rose(
                at: point,
                radius: radius,
                open: growth,
                turn: seed * 6.28 + Double(index) * 1.7,
                palette: palette,
                in: &context
            )
        }
        let leaves: [(dx: CGFloat, dy: CGFloat, angle: Double, length: CGFloat, width: CGFloat)] = [
            (-0.35, 0.6, 2.2, 1.1, 0.5),
            (0.4, -0.55, -0.8, 0.9, 0.42)
        ]
        for leafSpec in leaves {
            leaf(
                from: CGPoint(
                    x: centre.x + base * leafSpec.dx,
                    y: centre.y + base * leafSpec.dy
                ),
                angle: leafSpec.angle + seed,
                length: base * leafSpec.length,
                width: base * leafSpec.width,
                palette: palette,
                in: &context
            )
        }
    }

    /// A rose in Type Garden's manner: five broad petals around a tighter
    /// heart, with the pale loops and spiral that give it its hand-drawn face.
    private static func rose(
        at centre: CGPoint,
        radius: CGFloat,
        open: Double,
        turn: Double,
        palette: FlowersPalette,
        in context: inout GraphicsContext
    ) {
        guard radius > 1.2 else { return }
        let spread = 0.45 + 0.55 * min(max(open, 0), 1)

        for petal in 0..<5 {
            let angle = turn
                + Double(petal) * 2 * .pi / 5
                + 0.12 * sin(Double(petal) * 2.1 + turn)
            let distance = radius * 0.36 * spread
            let petalCentre = polar(centre, angle: angle, radius: distance)
            let path = petalPath(
                centre: petalCentre,
                length: radius * (0.66 + 0.05 * sin(Double(petal) * 1.7 + turn)),
                width: radius * (0.46 + 0.04 * cos(Double(petal) * 2.3)),
                angle: angle
            )
            context.fill(path, with: .color(palette.rose))
        }
        context.fill(
            Path(ellipseIn: CGRect(
                x: centre.x - radius * 0.32,
                y: centre.y - radius * 0.32,
                width: radius * 0.64,
                height: radius * 0.64
            )),
            with: .color(palette.rose)
        )

        for petal in 0..<3 {
            let angle = turn + Double(petal) * 2 * .pi / 3 + 0.5
            let petalCentre = CGPoint(
                x: centre.x + CGFloat(cos(angle)) * radius * 0.12 * spread,
                y: centre.y + CGFloat(sin(angle)) * radius * 0.12 * spread
            )
            let path = petalPath(
                centre: petalCentre,
                length: radius * 0.36,
                width: radius * 0.26,
                angle: angle
            )
            context.fill(path, with: .color(palette.rose))
        }

        if radius > 2.2 {
            outline(
                centre: centre, radius: radius * 0.58, lobes: 5, turn: turn + 0.3,
                color: palette.line, lineWidth: max(0.45, radius * 0.045), in: &context
            )

            // Three petal veins run out from the heart, so the pale linework
            // reads as folded petals rather than a scribble in the middle.
            for vein in 0..<3 {
                let angle = turn + Double(vein) * 2 * .pi / 3 + 0.55
                var path = Path()
                let inner = CGPoint(
                    x: centre.x + CGFloat(cos(angle + 0.2)) * radius * 0.2,
                    y: centre.y + CGFloat(sin(angle + 0.2)) * radius * 0.2
                )
                let outer = CGPoint(
                    x: centre.x + CGFloat(cos(angle)) * radius * 0.56,
                    y: centre.y + CGFloat(sin(angle)) * radius * 0.56
                )
                let control = CGPoint(
                    x: centre.x + CGFloat(cos(angle + 0.12)) * radius * 0.36,
                    y: centre.y + CGFloat(sin(angle + 0.12)) * radius * 0.36
                )
                path.move(to: inner)
                path.addQuadCurve(to: outer, control: control)
                context.stroke(
                    path,
                    with: .color(palette.line.opacity(0.85)),
                    style: StrokeStyle(lineWidth: max(0.4, radius * 0.035), lineCap: .round)
                )
            }

            context.stroke(
                spiral(
                    centre: centre, startAngle: turn, turns: 1.1,
                    startRadius: radius * 0.12, taper: 0.8, steps: 12
                ),
                with: .color(palette.line.opacity(0.9)),
                style: StrokeStyle(lineWidth: max(0.4, radius * 0.03), lineCap: .round)
            )
        }
    }

    /// A point on a circle around a centre: the polar construction shared by
    /// petals, leaves, curls and rings.
    private static func polar(
        _ centre: CGPoint, angle: Double, radius: CGFloat, scale: CGFloat = 1
    ) -> CGPoint {
        CGPoint(
            x: centre.x + CGFloat(cos(angle)) * radius * scale,
            y: centre.y + CGFloat(sin(angle)) * radius * scale
        )
    }

    /// The pale petal line inside a rose: a wavy ring, not a circle.
    private static func outline(
        centre: CGPoint,
        radius: CGFloat,
        lobes: Int,
        turn: Double,
        color: Color,
        lineWidth: CGFloat,
        in context: inout GraphicsContext
    ) {
        let steps = 56
        let points = (0...steps).map { step -> CGPoint in
            let angle = Double(step) / Double(steps) * 2 * .pi
            let wobble = 1 + 0.06 * sin(angle * Double(lobes) + turn)
            return polar(centre, angle: angle, radius: radius, scale: wobble)
        }
        context.stroke(
            polyline(points, closed: true),
            with: .color(color.opacity(0.9)),
            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
        )
    }

    /// A pointed leaf with a darker vein, filled in the vine's blue.
    private static func leaf(
        from base: CGPoint,
        angle: Double,
        length: CGFloat,
        width: CGFloat,
        palette: FlowersPalette,
        in context: inout GraphicsContext
    ) {
        let tip = polar(base, angle: angle, radius: length)
        let across = angle + .pi / 2
        let one = CGPoint(
            x: base.x + CGFloat(cos(angle)) * length * 0.5 + CGFloat(cos(across)) * width,
            y: base.y + CGFloat(sin(angle)) * length * 0.5 + CGFloat(sin(across)) * width
        )
        let two = CGPoint(
            x: base.x + CGFloat(cos(angle)) * length * 0.5 - CGFloat(cos(across)) * width,
            y: base.y + CGFloat(sin(angle)) * length * 0.5 - CGFloat(sin(across)) * width
        )

        var path = Path()
        path.move(to: base)
        path.addQuadCurve(to: tip, control: one)
        path.addQuadCurve(to: base, control: two)
        context.fill(path, with: .color(palette.stem))

        var vein = Path()
        vein.move(to: base)
        vein.addLine(to: tip)
        context.stroke(
            vein,
            with: .color(.black.opacity(0.22)),
            style: StrokeStyle(lineWidth: max(0.35, width * 0.08), lineCap: .round)
        )
    }

    /// A curling tendril at the end of a vine.
    private static func tendril(
        from start: CGPoint,
        angle: Double,
        radius: CGFloat,
        palette: FlowersPalette,
        lineWidth: CGFloat,
        in context: inout GraphicsContext
    ) {
        let centre = polar(start, angle: angle, radius: radius)
        context.stroke(
            spiral(
                centre: centre, startAngle: angle + .pi / 2, turns: 1.6,
                startRadius: radius, taper: 0.72, steps: 22
            ),
            with: .color(palette.stem),
            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
        )
    }

    /// A tapered spiral, shared by the tendril's curl and the rose's heart.
    private static func spiral(
        centre: CGPoint,
        startAngle: Double,
        turns: Double,
        startRadius: CGFloat,
        taper: CGFloat,
        steps: Int
    ) -> Path {
        polyline((0...steps).map { step -> CGPoint in
            let progress = Double(step) / Double(steps)
            let angle = startAngle + progress * turns * 2 * .pi
            let radius = startRadius * (1 - progress * Double(taper))
            return polar(centre, angle: angle, radius: radius)
        })
    }

    /// A path through points in order, optionally closed: the shared skeleton
    /// of the rose's wavy ring and the tendril's tapering spiral.
    private static func polyline(_ points: [CGPoint], closed: Bool = false) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        if closed { path.closeSubpath() }
        return path
    }

    /// Points on a gently wobbling ellipse, turned past a full circle so the
    /// loop ends in a curl instead of meeting itself.
    private static func orbitPoints(
        centre: CGPoint,
        rx: CGFloat,
        ry: CGFloat,
        phase: Double,
        turns: Double
    ) -> [CGPoint] {
        var points: [CGPoint] = []
        let steps = 32
        for step in 0...steps {
            let fraction = Double(step) / Double(steps)
            let angle = phase + fraction * turns * 2 * .pi
            let wobble = 1 + 0.13 * sin(angle * 3 + phase) + 0.06 * sin(angle * 7)
            points.append(CGPoint(
                x: centre.x + CGFloat(cos(angle)) * rx * wobble,
                y: centre.y + CGFloat(sin(angle)) * ry * wobble
            ))
        }
        return points
    }

    private static func cubicPoint(
        _ p0: CGPoint,
        _ p1: CGPoint,
        _ p2: CGPoint,
        _ p3: CGPoint,
        _ t: Double
    ) -> CGPoint {
        let u = 1 - t
        let a = u * u * u
        let b = 3 * u * u * t
        let c = 3 * u * t * t
        let d = t * t * t
        return CGPoint(
            x: Double(p0.x) * a + Double(p1.x) * b + Double(p2.x) * c + Double(p3.x) * d,
            y: Double(p0.y) * a + Double(p1.y) * b + Double(p2.y) * c + Double(p3.y) * d
        )
    }

    /// Catmull-Rom through the points as cubic Béziers, so a handful of points
    /// becomes the soft, hand-drawn vine Type Garden draws.
    private static func smoothPath(_ points: [CGPoint]) -> Path {
        guard points.count > 1 else { return Path() }
        var path = Path()
        path.move(to: points[0])
        for index in 0..<(points.count - 1) {
            let p0 = points[max(index - 1, 0)]
            let p1 = points[index]
            let p2 = points[index + 1]
            let p3 = points[min(index + 2, points.count - 1)]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
        return path
    }

    /// One oval petal, long along the angle it is turned to.
    private static func petalPath(
        centre: CGPoint,
        length: CGFloat,
        width: CGFloat,
        angle: Double
    ) -> Path {
        // Four cubic quarters, not a polygon: a petal stays a smooth curve at
        // every size, which is what keeps the large roses from faceting.
        let cosA = CGFloat(cos(angle))
        let sinA = CGFloat(sin(angle))
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(
                x: centre.x + x * cosA - y * sinA,
                y: centre.y + x * sinA + y * cosA
            )
        }
        let k: CGFloat = 0.5523
        var path = Path()
        path.move(to: point(0, -length))
        path.addCurve(
            to: point(width, 0),
            control1: point(k * width, -length),
            control2: point(width, -k * length)
        )
        path.addCurve(
            to: point(0, length),
            control1: point(width, k * length),
            control2: point(k * width, length)
        )
        path.addCurve(
            to: point(-width, 0),
            control1: point(-k * width, length),
            control2: point(-width, k * length)
        )
        path.addCurve(
            to: point(0, -length),
            control1: point(-width, -k * length),
            control2: point(-k * width, -length)
        )
        path.closeSubpath()
        return path
    }

    /// A stable 0...1 from a row, a word or step, and a salt: the garden's
    /// shapes stay put from frame to frame while only its growth and boil move.
    private static func germ(_ row: Int, _ index: Int, _ salt: Int) -> Double {
        let value = sin(Double(row) * 12.9898 + Double(index) * 78.233 + Double(salt) * 37.719) * 43758.5453
        return value - floor(value)
    }
}
