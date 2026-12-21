import AppKit
import SwiftUI

/// The colours of the Terminal style: one dark screen for every language, and
/// a syntax palette per language so Python, Java, C++, Ruby and Swift each
/// read as themselves.
enum TerminalPalette {
    /// The screen behind the code. A flat colour, so a surface that measures
    /// its backdrop (the visual matrix) sees one colour everywhere.
    static let background = Color(red: 0.020, green: 0.024, blue: 0.031)
    static let text = Color(red: 0.91, green: 0.94, blue: 0.96)
    static let punctuation = Color(red: 0.45, green: 0.49, blue: 0.55)
    static let lineNumber = Color(red: 0.30, green: 0.34, blue: 0.39)
    static let home = Color(red: 0.40, green: 0.45, blue: 0.52)
    static let prompt = Color(red: 0.42, green: 0.68, blue: 0.92)
}

extension TerminalLanguage {
    /// The keyword or call around the string.
    var keywordColor: Color {
        switch self {
        case .python: return Color(red: 1.00, green: 0.85, blue: 0.40)
        case .java: return Color(red: 0.49, green: 0.81, blue: 1.00)
        case .cpp: return Color(red: 0.78, green: 0.57, blue: 0.92)
        case .ruby: return Color(red: 1.00, green: 0.43, blue: 0.61)
        case .swift: return Color(red: 1.00, green: 0.62, blue: 0.26)
        }
    }

    /// The colour of the lyric words inside the quotes.
    var stringColor: Color {
        switch self {
        case .python: return Color(red: 0.65, green: 0.89, blue: 0.18)
        case .java: return Color(red: 0.91, green: 0.77, blue: 0.42)
        case .cpp: return Color(red: 0.55, green: 0.84, blue: 0.79)
        case .ruby: return Color(red: 0.95, green: 0.76, blue: 0.56)
        case .swift: return Color(red: 0.49, green: 0.91, blue: 0.53)
        }
    }

    /// The word being sung takes the brightest ink on the screen.
    var activeColor: Color { .white }
}

/// One lyric line on the terminal, with the words split into the rows they
/// wrap into. The prompt is drawn separately.
private struct TerminalLine {
    let number: Int
    let words: [String]
    let rows: [[Int]]
    let isCurrent: Bool
    let opacity: Double
}

/// The whole screen at one font size: where the code column starts, how wide
/// the block is and how tall it grows. Built once per frame at most, and only
/// rebuilt when the line or the canvas changes size.
private struct TerminalPlan {
    let font: CGFloat
    let lineHeight: CGFloat
    let numberWidth: CGFloat
    /// The x offset from the block's left edge to the keyword.
    let stringOffset: CGFloat
    let lines: [TerminalLine]
    let width: CGFloat
    /// The widest line before and after the sung one, measured even when that
    /// line is too wide to keep. The shrink loop reads it so a narrow card can
    /// make room for the context instead of losing it, and a line too long for
    /// the smallest size is still dropped.
    let contextWidth: CGFloat
    let height: CGFloat

    /// The prompt row plus every code row.
    var rowCount: Int { lines.reduce(1) { $0 + $1.rows.count } }
}

extension LyricsRenderer {
    /// The one code line a language types for a lyric. Exposed so the check
    /// suite can prove each language's call and escaping without a window.
    static func terminalCode(_ words: [String], language: TerminalLanguage) -> String {
        language.keyword + language.opener + terminalString(words) + language.closer
    }

    /// A word's text ready for a string literal: a backslash and a quote are
    /// escaped so a lyric cannot end the string early.
    private static func terminalString(_ words: [String]) -> String {
        words.map { word in
            word
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
        }.joined(separator: " ")
    }

    /// A terminal screen: each lyric line becomes one call in the chosen
    /// language, with that language's syntax colours. The sung line types in
    /// word by word, the line before and after stay dim around it, and a block
    /// cursor follows the voice.
    static func drawTerminal(
        _ frame: LyricFrame,
        lines: [LyricLine],
        language: TerminalLanguage,
        drawsBackground: Bool = true,
        size: CGSize,
        in context: inout GraphicsContext
    ) {
        AppTypography.register()
        // With the desktop album art on, the dark screen is skipped so the
        // syntax-coloured code sits on the art instead.
        if drawsBackground {
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .color(TerminalPalette.background)
            )
        }
        guard let line = frame.line, lines.indices.contains(frame.index) else { return }
        // The intro is an empty screen: no prompt and no code until the first
        // word is sung, as every other style keeps the unsung line hidden.
        guard frame.revealedWordCount > 0 else { return }
        let words = LyricScript.words(of: line.text)
        guard !words.isEmpty else { return }

        let compact = size.width < compactWidth
        let maxWidth = size.width * (compact ? 0.90 : 0.84)
        let previous = frame.index > 0 ? lines[frame.index - 1].text : ""
        let next = frame.index + 1 < lines.count ? lines[frame.index + 1].text : ""
        let maxRows = compact ? 5 : 9
        let maxHeight = size.height * 0.84
        let initialFont = min(
            max(min(size.width * (compact ? 0.035 : 0.026), size.height * 0.11), 9),
            36
        )

        // One face for the whole screen: a line that does not fit shrinks the
        // screen rather than running off it, and a wrapped line takes more
        // rows than the card has room for, so both are checked here.
        func fit(lineHeightFactor: CGFloat, maxRows: Int) -> (font: CGFloat, plan: TerminalPlan) {
            var font = initialFont
            var plan = terminalPlan(
                words: words,
                previous: previous,
                next: next,
                number: frame.index + 1,
                language: language,
                font: font,
                maxWidth: maxWidth,
                lineHeightFactor: lineHeightFactor
            )
            var attempts = 0
            while (plan.width > maxWidth
                   || plan.contextWidth > maxWidth
                   || plan.rowCount > maxRows
                   || plan.height > maxHeight),
                  font > 4,
                  attempts < 60 {
                font *= 0.93
                plan = terminalPlan(
                    words: words,
                    previous: previous,
                    next: next,
                    number: frame.index + 1,
                    language: language,
                    font: font,
                    maxWidth: maxWidth,
                    lineHeightFactor: lineHeightFactor
                )
                attempts += 1
            }
            return (font, plan)
        }

        var (font, plan) = fit(lineHeightFactor: 1.85, maxRows: maxRows)
        // A very long line on the small card would otherwise shrink below a
        // readable size. The card has room for more, tighter rows, so use them
        // instead of a tiny face.
        if compact, font < 7 {
            let dense = fit(lineHeightFactor: 1.35, maxRows: 10)
            if dense.font > font {
                font = dense.font
                plan = dense.plan
            }
        }

        let left = (size.width - plan.width) / 2
        // The card's header sits over the top of the canvas; a tall block
        // starts below it rather than behind it.
        let topInset: CGFloat = compact ? 17 : 0
        let top = max(topInset, (size.height - plan.height) / 2)
        let space = terminalWidth(" ", font: font)
        drawTerminalPrompt(
            language: language,
            font: font * 0.78,
            at: CGPoint(x: left, y: top + plan.lineHeight / 2),
            in: &context
        )

        var y = top + plan.lineHeight * 1.5
        for line in plan.lines {
            let revealed = line.isCurrent ? min(frame.revealedWordCount, line.words.count) : line.words.count
            let active = line.isCurrent && revealed > 0
                ? min(frame.activeWord, revealed - 1)
                : -1
            for (rowIndex, row) in line.rows.enumerated() {
                drawTerminalRow(
                    line: line,
                    row: row,
                    rowIndex: rowIndex,
                    revealed: revealed,
                    active: active,
                    language: language,
                    plan: plan,
                    space: space,
                    left: left,
                    y: y,
                    in: &context
                )
                y += plan.lineHeight
            }
        }
    }

    // MARK: - Layout

    private static func terminalPlan(
        words: [String],
        previous: String,
        next: String,
        number: Int,
        language: TerminalLanguage,
        font: CGFloat,
        maxWidth: CGFloat,
        lineHeightFactor: CGFloat = 1.85
    ) -> TerminalPlan {
        let lineHeight = font * lineHeightFactor
        let numberWidth = terminalWidth("000", font: font) + font * 0.9
        let keywordWidth = terminalWidth(language.keyword, font: font, medium: true)
        let openerWidth = terminalWidth(language.opener, font: font)
        let closerWidth = terminalWidth(language.closer, font: font)
        let space = terminalWidth(" ", font: font)
        let stringOffset = numberWidth + keywordWidth + openerWidth

        let widths = words.map { terminalWidth($0, font: font) }
        let rows = rowBreaks(
            widths: widths,
            maxWidth: max(maxWidth - stringOffset, font * 4),
            spacing: space
        )

        var blockWidth = stringOffset
        for (index, row) in rows.enumerated() {
            // The closing call sits after the last word, so the widest row is
            // measured with it and the block never runs past the canvas.
            let closer = index == rows.count - 1 ? closerWidth : 0
            blockWidth = max(
                blockWidth,
                stringOffset + rowWidth(row, widths: widths, space: space) + closer
            )
        }

        var contextWidth: CGFloat = 0
        func contextLine(_ text: String, number: Int, opacity: Double) -> TerminalLine? {
            let contextWords = LyricScript.words(of: text)
            guard !contextWords.isEmpty else { return nil }
            let contextWidths = contextWords.map { terminalWidth($0, font: font) }
            let contextRows = rowBreaks(
                widths: contextWidths,
                maxWidth: max(maxWidth - stringOffset, font * 4),
                spacing: space
            )
            var width = stringOffset + closerWidth
            for (index, row) in contextRows.enumerated() {
                let closer = index == contextRows.count - 1 ? closerWidth : 0
                width = max(
                    width,
                    stringOffset + rowWidth(row, widths: contextWidths, space: space) + closer
                )
            }
            contextWidth = max(contextWidth, width)
            guard width <= maxWidth else { return nil }
            blockWidth = max(blockWidth, width)
            return TerminalLine(
                number: number,
                words: contextWords,
                rows: contextRows,
                isCurrent: false,
                opacity: opacity
            )
        }

        var lines: [TerminalLine] = []
        if let before = contextLine(previous, number: number - 1, opacity: 0.45) {
            lines.append(before)
        }
        lines.append(
            TerminalLine(
                number: number,
                words: words,
                rows: rows,
                isCurrent: true,
                opacity: 1
            )
        )
        if let after = contextLine(next, number: number + 1, opacity: 0.3) {
            lines.append(after)
        }

        let height = lineHeight * CGFloat(lines.reduce(1) { $0 + $1.rows.count })
        return TerminalPlan(
            font: font,
            lineHeight: lineHeight,
            numberWidth: numberWidth,
            stringOffset: stringOffset,
            lines: lines,
            width: blockWidth,
            contextWidth: contextWidth,
            height: height
        )
    }

    private static func rowWidth(_ indices: [Int], widths: [CGFloat], space: CGFloat) -> CGFloat {
        guard !indices.isEmpty else { return 0 }
        return indices.reduce(0) { $0 + widths[$1] } + space * CGFloat(indices.count - 1)
    }

    // MARK: - Drawing

    private static func drawTerminalPrompt(
        language: TerminalLanguage,
        font: CGFloat,
        at point: CGPoint,
        in context: inout GraphicsContext
    ) {
        let home = context.resolve(
            Text("~/Music")
                .font(AppTypography.interface(font))
                .foregroundStyle(TerminalPalette.home)
        )
        context.draw(home, at: point, anchor: .leading)
        var x = point.x + terminalWidth("~/Music", font: font) + font * 0.7
        let dollar = context.resolve(
            Text("$")
                .font(AppTypography.interface(font, weight: .medium))
                .foregroundStyle(TerminalPalette.prompt)
        )
        context.draw(dollar, at: CGPoint(x: x, y: point.y), anchor: .leading)
        x += terminalWidth("$", font: font, medium: true) + font * 0.7
        let command = context.resolve(
            Text(language.command)
                .font(AppTypography.interface(font))
                .foregroundStyle(TerminalPalette.punctuation)
        )
        context.draw(command, at: CGPoint(x: x, y: point.y), anchor: .leading)
    }

    private static func drawTerminalRow(
        line: TerminalLine,
        row: [Int],
        rowIndex: Int,
        revealed: Int,
        active: Int,
        language: TerminalLanguage,
        plan: TerminalPlan,
        space: CGFloat,
        left: CGFloat,
        y: CGFloat,
        in context: inout GraphicsContext
    ) {
        let font = plan.font
        let first = rowIndex == 0
        let last = rowIndex == line.rows.count - 1
        let complete = !line.isCurrent || revealed == line.words.count
        var x = left + plan.numberWidth

        var rowContext = context
        rowContext.opacity = line.opacity

        if first {
            let number = rowContext.resolve(
                Text("\(line.number)")
                    .font(AppTypography.interface(font))
                    .foregroundStyle(TerminalPalette.lineNumber)
            )
            rowContext.draw(
                number,
                at: CGPoint(x: left + plan.numberWidth - font * 0.6, y: y),
                anchor: .trailing
            )
        } else {
            x += plan.stringOffset - plan.numberWidth
        }

        // A right-to-left string is drawn as one bidi run, so its words keep
        // their reading order and the quotes stay around them. The active
        // word still takes the bright ink, and there is no block cursor: its
        // place inside a bidi run is not a simple x offset.
        if LyricScript.direction(of: line.words.joined(separator: " ")) == .rightToLeft {
            var text = Text("")
            if first {
                text = Text(language.keyword)
                    .font(AppTypography.interface(font, weight: .medium))
                    .foregroundStyle(language.keywordColor)
                    + Text(language.opener)
                        .font(AppTypography.interface(font))
                        .foregroundStyle(TerminalPalette.punctuation)
            }
            for (place, index) in row.enumerated() {
                if line.isCurrent, index >= revealed { break }
                if place > 0 {
                    text = text + Text(" ").font(AppTypography.interface(font))
                }
                let isActive = index == active
                text = text + Text(line.words[index])
                    .font(AppTypography.interface(font, weight: isActive ? .medium : .regular))
                    .foregroundStyle(isActive ? language.activeColor : language.stringColor)
            }
            if last, complete {
                text = text + Text(language.closer)
                    .font(AppTypography.interface(font))
                    .foregroundStyle(TerminalPalette.punctuation)
            }
            rowContext.draw(rowContext.resolve(text), at: CGPoint(x: x, y: y), anchor: .leading)
            return
        }

        if first {
            let keyword = rowContext.resolve(
                Text(language.keyword)
                    .font(AppTypography.interface(font, weight: .medium))
                    .foregroundStyle(language.keywordColor)
            )
            rowContext.draw(keyword, at: CGPoint(x: x, y: y), anchor: .leading)
            x += terminalWidth(language.keyword, font: font, medium: true)
            let opener = rowContext.resolve(
                Text(language.opener)
                    .font(AppTypography.interface(font))
                    .foregroundStyle(TerminalPalette.punctuation)
            )
            rowContext.draw(opener, at: CGPoint(x: x, y: y), anchor: .leading)
            x += terminalWidth(language.opener, font: font)
        }

        let widths = row.map { terminalWidth(line.words[$0], font: font) }
        var cursor = x
        for (place, index) in row.enumerated() {
            // The current line is typed: the words the song has not reached
            // are not drawn yet, so the cursor sits where the typing is.
            if line.isCurrent, index >= revealed { break }
            if place > 0 { cursor += space }
            let isActive = index == active
            let text = rowContext.resolve(
                Text(line.words[index])
                    .font(AppTypography.interface(font, weight: isActive ? .medium : .regular))
                    .foregroundStyle(isActive ? language.activeColor : language.stringColor)
            )
            rowContext.draw(text, at: CGPoint(x: cursor, y: y), anchor: .leading)
            cursor += widths[place]
            if line.isCurrent, revealed < line.words.count, index == revealed - 1 {
                drawTerminalCursor(
                    at: cursor + space * 0.35,
                    font: font,
                    y: y,
                    color: language.activeColor,
                    in: &rowContext
                )
            }
        }

        if last, complete {
            let closer = rowContext.resolve(
                Text(language.closer)
                    .font(AppTypography.interface(font))
                    .foregroundStyle(TerminalPalette.punctuation)
            )
            rowContext.draw(closer, at: CGPoint(x: cursor, y: y), anchor: .leading)
        }
    }

    private static func drawTerminalCursor(
        at x: CGFloat,
        font: CGFloat,
        y: CGFloat,
        color: Color,
        in context: inout GraphicsContext
    ) {
        let rect = CGRect(
            x: x,
            y: y - font * 0.52,
            width: font * 0.15,
            height: font * 1.04
        )
        context.fill(Path(rect), with: .color(color.opacity(0.9)))
    }

    // MARK: - Measurement

    private static func terminalWidth(
        _ text: String,
        font: CGFloat,
        medium: Bool = false
    ) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: terminalFace(font, medium: medium)]).width
    }

    private static func terminalFace(_ size: CGFloat, medium: Bool = false) -> NSFont {
        AppTypography.register()
        let name = medium ? AppTypography.interfaceMediumName : AppTypography.interfaceName
        return NSFont(name: name, size: size)
            ?? NSFont.monospacedSystemFont(ofSize: size, weight: medium ? .medium : .regular)
    }
}
