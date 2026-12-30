import Foundation

struct LyricLine: Codable, Equatable {
    var start: Double
    var text: String
    /// Enhanced LRC times every word itself; these are those stamps, one per
    /// word of `text`, already moved by the file's offset. Nil for the usual
    /// line-level LRC, where the words are timed from the line alone.
    var cues: [Double]? = nil
}

enum LRC {
    /// Parses LRC into sorted lines. Accepts several timestamps per line and
    /// both `.xx` and `:xx` fraction separators, and ignores metadata tags.
    /// `[offset:±n]` moves every stamp — a positive value, by the LRC
    /// convention, shows the lines sooner — and enhanced LRC's `<mm:ss.xx>`
    /// word tags keep each word's own time.
    static func parse(_ source: String) -> [LyricLine] {
        let pattern = try! NSRegularExpression(
            pattern: "\\[(\\d{1,3}):(\\d{1,2})(?:[.:](\\d{1,3}))?\\]"
        )
        let (shift, body) = offset(in: source)
        var lines: [LyricLine] = []

        for rawLine in body.components(separatedBy: .newlines) {
            let ns = rawLine as NSString
            let matches = pattern.matches(in: rawLine, range: NSRange(location: 0, length: ns.length))

            var text = rawLine
            for match in matches.reversed() {
                text = (text as NSString).replacingCharacters(in: match.range, with: "")
            }
            text = text.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { continue }

            let first = matches.first.map { seconds(of: $0, in: ns) - shift }
            let worded = words(in: text, at: first, shift: shift)

            guard !matches.isEmpty else {
                // An enhanced line without a `[..]` stamp is timed from its
                // first word, which is where its words start.
                guard let worded, let start = worded.starts.first else { continue }
                lines.append(LyricLine(start: max(0, start), text: worded.text, cues: worded.starts))
                continue
            }

            // Word stamps are absolute times: they only fit one copy of the
            // line, so a repeated line keeps its text without them.
            let shown = worded?.text ?? text
            let cues = matches.count == 1 ? worded?.starts : nil
            for match in matches {
                lines.append(
                    LyricLine(
                        start: max(0, seconds(of: match, in: ns) - shift),
                        text: shown,
                        cues: cues
                    )
                )
            }
        }

        return lines.sorted { $0.start < $1.start }
    }

    /// `[offset:±n]` in milliseconds, wherever it sits, and the source
    /// without those tags. A positive value shows every line sooner, so it is
    /// subtracted from every stamp; no stamp ever goes below zero.
    private static func offset(in source: String) -> (shift: Double, body: String) {
        let pattern = try! NSRegularExpression(
            pattern: "\\[offset:\\s*([+-]?\\d+)\\s*\\]",
            options: [.caseInsensitive]
        )
        let ns = source as NSString
        let range = NSRange(location: 0, length: ns.length)

        var shift = 0.0
        if let match = pattern.firstMatch(in: source, range: range),
           match.range(at: 1).location != NSNotFound {
            shift = (Double(ns.substring(with: match.range(at: 1))) ?? 0) / 1000
        }

        let body = pattern.stringByReplacingMatches(in: source, range: range, withTemplate: "")
        return (shift, body)
    }

    /// A stamp's time in seconds: a two-digit fraction is hundredths and a
    /// three-digit one milliseconds.
    private static func seconds(of match: NSTextCheckingResult, in text: NSString) -> Double {
        let minutes = Double(text.substring(with: match.range(at: 1))) ?? 0
        let seconds = Double(text.substring(with: match.range(at: 2))) ?? 0
        var fraction = 0.0
        if match.range(at: 3).location != NSNotFound {
            let digits = text.substring(with: match.range(at: 3))
            fraction = (Double(digits) ?? 0) / pow(10, Double(digits.count))
        }
        return minutes * 60 + seconds + fraction
    }

    /// A match's UTF-16 range as text, so the tags can be cut without the
    /// NSString string methods the compiler asks callers not to use.
    private static func string(_ text: String, _ range: NSRange) -> String? {
        guard let range = Range(range, in: text) else { return nil }
        return String(text[range])
    }

    /// Enhanced LRC's own word stamps: the words before the first tag belong
    /// to the line's stamp, each `<mm:ss.xx>` times the words after it up to
    /// the next one, and several words inside one tag are spread across its
    /// span by length. Nil for a plain line.
    private static func words(
        in line: String,
        at start: Double?,
        shift: Double
    ) -> (text: String, starts: [Double])? {
        let pattern = try! NSRegularExpression(
            pattern: "<(\\d{1,3}):(\\d{1,2})(?:[.:](\\d{1,3}))?>"
        )
        let ns = line as NSString
        let tags = pattern.matches(in: line, range: NSRange(location: 0, length: ns.length))
        guard !tags.isEmpty else { return nil }

        var slots: [(start: Double, end: Double?, words: [String])] = []
        let lead = string(line, NSRange(location: 0, length: tags[0].range.location))?
            .trimmingCharacters(in: .whitespaces) ?? ""
        if !lead.isEmpty {
            let first = seconds(of: tags[0], in: ns) - shift
            let from = max(0, start ?? first)
            slots.append((from, first > from ? first : nil, lead.split(separator: " ").map(String.init)))
        }

        for (index, tag) in tags.enumerated() {
            let from = tag.range.location + tag.range.length
            let to = index + 1 < tags.count ? tags[index + 1].range.location : ns.length
            let piece = string(line, NSRange(location: from, length: max(0, to - from)))?
                .trimmingCharacters(in: .whitespaces) ?? ""
            guard !piece.isEmpty else { continue }

            let slotStart = max(0, seconds(of: tag, in: ns) - shift)
            let slotEnd = index + 1 < tags.count
                ? max(0, seconds(of: tags[index + 1], in: ns) - shift)
                : nil
            slots.append((slotStart, slotEnd, piece.split(separator: " ").map(String.init)))
        }
        guard !slots.isEmpty else { return nil }

        var words: [String] = []
        var starts: [Double] = []
        for slot in slots {
            let span = slot.end.map { max($0 - slot.start, 0.0001) }
                ?? Double(slot.words.count) * 0.3
            words.append(contentsOf: slot.words)
            starts.append(
                contentsOf: LyricWords.starts(slot.words, from: slot.start, to: slot.start + span)
            )
        }
        return (words.joined(separator: " "), starts)
    }
}

/// How a line's time is shared out by its words. A line-level LRC only says
/// when the line starts, so a word's weight estimates how long it is sung:
/// one beat per syllable, and a beat after punctuation, where a breath is
/// taken. That follows the voice far closer than counting letters.
enum LyricWords {
    /// One word's weight: its syllables, plus a pause where it ends on
    /// punctuation, so a held word or a breath keeps its share.
    static func weight(of word: String) -> Double {
        // A CJK character is a beat of its own: counting Latin vowels would
        // give 让人猝不及防的 the same beat as 东西, so a long phrase would be
        // sung as fast as a short one.
        let cjk = LyricScript.cjkCharacters(in: word)
        var weight = Double(cjk > 0 ? cjk : syllables(of: word))
        if let last = word.last, ".,;:!?…—–，。！？、；：".contains(last) {
            weight += 0.5
        }
        return weight
    }

    /// Where each word starts when `from..<to` is shared by weight.
    static func starts(_ words: [String], from: Double, to: Double) -> [Double] {
        let weights = words.map { weight(of: $0) }
        let total = weights.reduce(0, +)
        let span = max(to - from, 0.0001)
        var starts: [Double] = []
        var cumulative = 0.0
        for weight in weights {
            starts.append(from + span * (cumulative / max(total, 1)))
            cumulative += weight
        }
        return starts
    }

    /// The vowels a word is sung on: a run of vowels is one syllable, and a
    /// silent final "e" adds none.
    private static func syllables(of word: String) -> Int {
        let lower = word.lowercased()
        var count = 0
        var previous = false
        for character in lower {
            let vowel = vowels.contains(character)
            if vowel, !previous { count += 1 }
            previous = vowel
        }
        // A final "e" after a consonant is usually silent ("love", "more"),
        // but after a vowel it is sounded ("Stephanie" ends in "ie").
        let silent = lower.hasSuffix("e")
            && lower.dropLast().last.map { !vowels.contains($0) } == true
        if count > 1, silent { count -= 1 }
        return max(count, 1)
    }

    private static let vowels: Set<Character> = [
        "a", "e", "i", "o", "u", "y",
        "à", "á", "â", "ä", "ã", "å", "è", "é", "ê", "ë", "ì", "í", "î", "ï",
        "ò", "ó", "ô", "ö", "õ", "ø", "ù", "ú", "û", "ü", "ý", "ÿ"
    ]
}

/// How a line is cut into words, and which way it reads. Latin lines are cut
/// on their spaces; Chinese and Japanese are written without them, so those
/// lines are cut by script instead — the whole line would otherwise be one
/// giant word, one huge star on the island.
enum LyricScript {
    /// Which way a line reads. Its first letter decides, so a line that opens
    /// on a bracket still reads the way its words do.
    enum Direction: Equatable {
        case leftToRight
        case rightToLeft
    }

    /// The length a CJK phrase is cut at, so a phrase with no particle or
    /// function word in it never becomes one giant star. Six is long enough
    /// for a whole Japanese verb phrase (止まらないのは) or Chinese phrase
    /// (眼泪中明白) and short enough for the card. A lone last character then
    /// joins the phrase before it, so a word can run one character past this.
    static let phraseLimit = 6

    /// A line's words in reading order, cut on spaces where the line has
    /// them and by script where it has none. A CJK line can still carry a
    /// space (十年之前我不认识你 (live)), so each piece is cut on its own
    /// rather than left as one giant word.
    static func words(of text: String) -> [String] {
        let spaced = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard hasCJK(text) else { return spaced }
        guard spaced.count > 1 else { return groups(of: text) }
        return spaced.flatMap { groups(of: $0) }
    }

    /// The direction a line is read in, from its first letter.
    static func direction(of text: String) -> Direction {
        for character in text where character.isLetter {
            guard let scalar = character.unicodeScalars.first else { continue }
            return rightToLeftRanges.contains { $0.contains(scalar.value) }
                ? .rightToLeft
                : .leftToRight
        }
        return .leftToRight
    }

    /// A line with no spaces cut by script: a CJK run in its own words, and
    /// any other run — a Latin word, a number — kept whole. Each run's words
    /// are joined onto the line as they are cut, so the join only changes a
    /// Chinese run's final words at the seam.
    private static func groups(of text: String) -> [String] {
        var words: [String] = []
        var run = ""
        var cjk = false

        func flush() {
            guard !run.isEmpty else { return }
            defer { run = "" }
            words = ChineseCut.joined(words, with: cjk ? cjkWords(of: run) : [run])
        }

        for character in text {
            let isCJK = character.unicodeScalars.contains { scalar in
                scriptRanges.contains { $0.contains(scalar.value) }
            }
            if isCJK != cjk {
                flush()
                cjk = isCJK
            }
            run.append(character)
        }
        flush()

        return ChineseCut.finished(words)
    }

    /// A Japanese run cut where a singer breathes: after a closing punctuation
    /// mark and after a particle, so 名前を呼ぶ keeps its phrases whole instead
    /// of being chopped every two characters. A phrase longer than the limit is
    /// still cut, so no word becomes one giant star. Chinese has its own loop
    /// in LyricsChinese.swift.
    private static func phrases(of run: String) -> [String] {
        let characters = Array(run)
        let cap = phraseLimit
        var words: [String] = []
        var group = ""

        func flush() {
            guard !group.isEmpty else { return }
            words.append(group)
            group = ""
        }

        /// Cuts a phrase that has reached the cap, after its last particle or
        /// function word where it has one, so the cut lands where a singer
        /// breathes rather than inside a kana word (いつまでも|そばにいて). A
        /// mark in the first half of the phrase is part of the word
        /// (ひらがな|だけ), not a seam.
        func cut() {
            let phrase = Array(group)
            if let last = phrase.indices.last(where: { isParticle(phrase[$0]) }),
               last > 0, last >= phrase.count / 2 {
                words.append(String(phrase[...last]))
                group = String(phrase[(last + 1)...])
            } else {
                flush()
            }
        }

        for (index, character) in characters.enumerated() {
            if isPunctuation(character) {
                if opens(character) {
                    // A bracket belongs to the word it opens.
                    flush()
                    group = String(character)
                } else {
                    group.append(character)
                    flush()
                }
                continue
            }

            // A kanji after kana starts a word: the kana ended the verb before
            // it, and 呼ぶ夜 would otherwise join two words into one.
            if !group.isEmpty,
               let previous = index > 0 ? characters[index - 1] : nil,
               isKana(previous), isKanji(character) {
                flush()
            }

            // A phrase never runs on, unless it is a katakana word, which is
            // one word however long it is.
            if !group.isEmpty, group.count >= cap, !group.allSatisfy({ isKatakana($0) }) {
                cut()
            }

            group.append(character)

            // A particle closes the phrase it ends when the next character
            // starts something new; kana after it is usually the rest of the
            // same word (おにぎり, ありがとう).
            if isParticle(character), closes(at: index, in: characters) {
                flush()
            }
        }
        flush()
        return words
    }

    /// A CJK run's words. Japanese is cut on its particles and joined as the
    /// line is assembled; Chinese owns its rule, its repair, its dictionary
    /// and its join in LyricsChinese.swift.
    private static func cjkWords(of run: String) -> [String] {
        run.contains { isKana($0) } ? phrases(of: run) : ChineseCut.words(of: run)
    }

    /// Whether the particle at `index` ends its phrase: a phrase needs a word
    /// before it, and what follows has to start a new one — a kanji, a
    /// katakana word, punctuation, or the end of the line. Kana after the
    /// particle is usually the rest of the same word, so ありがとう, おにぎり
    /// and 泣きながら stay whole.
    private static func closes(at index: Int, in characters: [Character]) -> Bool {
        guard index > 0 else { return false }
        guard index + 1 < characters.count else { return true }
        let next = characters[index + 1]
        return isPunctuation(next) || isKanji(next) || isKatakana(next)
    }

    private static func hasCJK(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            scriptRanges.contains { $0.contains(scalar.value) }
        }
    }

    /// Whether a character is a Japanese particle, which ends the phrase it
    /// belongs to rather than starting a new one.
    private static func isParticle(_ character: Character) -> Bool {
        particles.contains(character)
    }

    /// How many CJK characters a word has — the beats it is sung on, so a
    /// long phrase can be given longer than a short one.
    static func cjkCharacters(in word: String) -> Int {
        word.filter { character in
            character.unicodeScalars.contains { scalar in
                scriptRanges.contains { $0.contains(scalar.value) }
            } && !isPunctuation(character)
        }.count
    }

    /// The punctuation that ends a phrase: a closing mark stays with the word
    /// before it, and a bracket stays with the word after it.
    static func isPunctuation(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first else { return false }
        return cjkPunctuation.contains { $0.contains(scalar.value) }
            || punctuation.contains { $0.contains(scalar.value) }
    }

    /// The brackets that hold the word after them — 「君の, (oh, “hello — so a
    /// line never opens on a star of its own.
    static func opens(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first else { return false }
        return openingPunctuation.contains(scalar.value)
    }

    /// Japanese kana, which tells a Japanese line from a Chinese one and where
    /// a word's ending runs.
    private static func isKana(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first else { return false }
        return kanaRanges.contains { $0.contains(scalar.value) }
    }

    /// A katakana word is one word however long it runs, so it is never cut.
    private static func isKatakana(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first else { return false }
        return katakanaRanges.contains { $0.contains(scalar.value) }
    }

    private static func isKanji(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first else { return false }
        return kanjiRanges.contains { $0.contains(scalar.value) }
    }

    /// The scripts written without spaces, from the punctuation blocks to the
    /// ideographs.
    private static let scriptRanges: [ClosedRange<UInt32>] = [
        0x1100...0x11FF,     // Hangul Jamo
        0x3000...0x303F,     // CJK punctuation
        0x3040...0x309F,     // Hiragana
        0x30A0...0x30FF,     // Katakana
        0x3100...0x312F,     // Bopomofo
        0x3400...0x4DBF,     // CJK extension A
        0x4E00...0x9FFF,     // CJK ideographs
        0xAC00...0xD7AF,     // Hangul syllables
        0xF900...0xFAFF,     // compatibility ideographs
        0xFF66...0xFF9F,     // halfwidth Katakana
        0x20000...0x2FA1F    // CJK extensions B and beyond
    ]

    private static let kanaRanges: [ClosedRange<UInt32>] = [
        0x3040...0x309F,     // Hiragana
        0x30A0...0x30FF,     // Katakana
        0x31F0...0x31FF,     // Katakana phonetic extensions
        0xFF66...0xFF9F      // halfwidth Katakana
    ]

    private static let katakanaRanges: [ClosedRange<UInt32>] = [
        0x30A0...0x30FF,     // Katakana
        0x31F0...0x31FF,     // Katakana phonetic extensions
        0xFF66...0xFF9F      // halfwidth Katakana
    ]

    private static let kanjiRanges: [ClosedRange<UInt32>] = [
        0x3400...0x4DBF,     // CJK extension A
        0x4E00...0x9FFF,     // CJK ideographs
        0xF900...0xFAFF,     // compatibility ideographs
        0x20000...0x2FA1F    // CJK extensions B and beyond
    ]

    /// The hiragana that end a phrase: the case particles. The sentence-final
    /// ones (か ね よ な わ) are left out on purpose — they sit inside kana words
    /// (さよなら, ありがとう, おにぎり), so a cut at one breaks the word rather
    /// than the phrase.
    private static let particles: Set<Character> = [
        "は", "が", "を", "に", "で", "と", "も", "へ", "や", "の"
    ]

    private static let cjkPunctuation: [ClosedRange<UInt32>] = [
        0x2010...0x2027,     // dashes, quotation marks, ellipsis
        0x3000...0x303F,     // CJK punctuation and brackets
        0xFE10...0xFE19,     // vertical forms
        0xFE30...0xFE4F,     // CJK compatibility forms
        0xFF01...0xFF20,     // fullwidth punctuation
        0xFF3B...0xFF40,     // fullwidth brackets
        0xFF5B...0xFF65      // fullwidth brackets and punctuation
    ]

    /// ASCII punctuation, which also ends a phrase.
    private static let punctuation: [ClosedRange<UInt32>] = [
        0x21...0x2F, 0x3A...0x40, 0x5B...0x60, 0x7B...0x7E
    ]

    private static let openingPunctuation: Set<UInt32> = [
        0x0028, 0x005B, 0x007B,           // ( [ {
        0x2018, 0x201C,                   // ‘ “
        0x3008, 0x300A, 0x300C, 0x300E,   // 〈 《 「 『
        0x3010, 0x3014, 0x3016,           // 【 〔 〖
        0x3018, 0x301A,                   // 〘 〚
        0xFF08, 0xFF3B, 0xFF5B            // （ ［ ｛
    ]

    /// The scripts written right to left, with their presentation forms, so an
    /// Arabic or Hebrew line can be laid out the way it is read.
    private static let rightToLeftRanges: [ClosedRange<UInt32>] = [
        0x0590...0x05FF,     // Hebrew
        0x0600...0x06FF,     // Arabic
        0x0700...0x074F,     // Syriac
        0x0750...0x077F,     // Arabic supplement
        0x0780...0x07BF,     // Thaana
        0x07C0...0x07FF,     // NKo
        0x0800...0x083F,     // Samaritan
        0x0840...0x085F,     // Mandaic
        0x08A0...0x08FF,     // Arabic extended-A
        0xFB1D...0xFB4F,     // Hebrew presentation forms
        0xFB50...0xFDFF,     // Arabic presentation forms A
        0xFE70...0xFEFF      // Arabic presentation forms B
    ]
}

struct LyricFrame {
    var index: Int = -1
    var line: LyricLine?
    var progress: Double = 0
    var words: [String] = []
    var wordProgress: [Double] = []
    var activeWord: Int = 0
    /// How many of the line's words have been reached on the lyric clock. The
    /// renderer keeps the rest off the canvas, so a line fills in as it is
    /// sung instead of arriving whole.
    var revealedWords: Int = 0
}

extension LyricFrame {
    /// The revealed count clamped to the words actually present.
    var revealedWordCount: Int {
        min(max(revealedWords, 0), words.count)
    }

    /// The frame cut down to the words already sung. Styles whose layout can
    /// simply grow with the line draw this copy; Lines and Stars keep the
    /// whole-line frame so their words never move as the song advances.
    var revealedPrefix: LyricFrame {
        let count = revealedWordCount
        var copy = self
        copy.words = Array(words.prefix(count))
        copy.wordProgress = Array(wordProgress.prefix(count))
        copy.activeWord = max(count - 1, 0)
        copy.revealedWords = count
        return copy
    }
}

enum LyricTiming {
    /// Line-level LRC turned into word-by-word progress by sharing the line
    /// out across its words by weight — syllables, with a breath after
    /// punctuation — or by the file's own word stamps when it has them.
    static func frame(at time: Double, lines: [LyricLine]) -> LyricFrame {
        guard !lines.isEmpty else { return LyricFrame() }

        // The intro is not "no lyrics": the words arrived before they are
        // sung, so the first line waits unlit until its stamp rather than the
        // placeholder covering the whole intro.
        var index = 0
        for (offset, line) in lines.enumerated() where line.start <= time {
            index = offset
        }

        let line = lines[index]
        let end = Self.end(of: index, lines: lines)
        let span = max(end - line.start, 0.25)
        let progress = min(max((time - line.start) / span, 0), 1)

        let words = LyricScript.words(of: line.text)
        guard !words.isEmpty else {
            return LyricFrame(index: index, line: line, progress: progress)
        }

        // Enhanced LRC times every word itself, so the sung word changes when
        // the file says it does rather than when the characters guess.
        if let cues = line.cues, cues.count == words.count {
            return timed(
                index: index,
                line: line,
                progress: progress,
                time: time,
                end: end,
                words: words,
                cues: cues
            )
        }

        // A line-level LRC gives no word stamps. Its words are shared across a
        // plausible sung span rather than the whole gap to the next line: a
        // long instrumental after a short line must not keep the line filling
        // in through the silence.
        let wordEnd = Self.wordEnd(of: line, words: words, lineEnd: end)
        let starts = LyricWords.starts(words, from: line.start, to: wordEnd)
        let progresses = share(of: starts, end: end, time: time)

        let active = progresses.firstIndex(where: { $0 < 0.999 }) ?? words.count - 1
        return LyricFrame(
            index: index,
            line: line,
            progress: progress,
            words: words,
            wordProgress: progresses,
            activeWord: active,
            revealedWords: revealed(in: starts, at: time)
        )
    }

    /// How many word starts the clock has passed. The first line waits unlit
    /// through an intro, so nothing is revealed before its own stamp.
    private static func revealed(in starts: [Double], at time: Double) -> Int {
        starts.prefix { $0 <= time }.count
    }

    /// Where a line's time ends: the next line's stamp, or — for the last
    /// line, which has none — a guess from its length, so its span is never
    /// zero and it is never sung the moment it starts.
    static func end(of index: Int, lines: [LyricLine]) -> Double {
        guard index + 1 < lines.count else {
            return lines[index].start + max(4.0, Double(lines[index].text.count) * 0.075)
        }
        return lines[index + 1].start
    }

    /// The end of the words' estimated singing, not the end of the line's
    /// turn. One beat per syllable at a natural pace, clamped to a phrase, so
    /// a plain line ends near the voice even when the next stamp is an
    /// instrumental away. Enhanced LRC never uses this: its own cues are
    /// exact.
    static func wordEnd(of line: LyricLine, words: [String], lineEnd: Double) -> Double {
        let beats = words.reduce(0) { $0 + LyricWords.weight(of: $1) }
        let estimate = min(7.0, max(2.4, beats * 0.55))
        return min(lineEnd, line.start + estimate)
    }

    /// A line with its own word stamps: the sung word is the last one whose
    /// stamp has started, and each word runs to the next stamp.
    private static func timed(
        index: Int,
        line: LyricLine,
        progress: Double,
        time: Double,
        end: Double,
        words: [String],
        cues: [Double]
    ) -> LyricFrame {
        var active = 0
        for (offset, start) in cues.enumerated() where start <= time {
            active = offset
        }

        let progresses = share(of: cues, end: end, time: time)

        return LyricFrame(
            index: index,
            line: line,
            progress: progress,
            words: words,
            wordProgress: progresses,
            activeWord: active,
            revealedWords: revealed(in: cues, at: time)
        )
    }

    /// How far each word has run towards its next stamp, from 0 to 1.
    private static func share(of starts: [Double], end: Double, time: Double) -> [Double] {
        starts.enumerated().map { offset, start in
            let stop = offset + 1 < starts.count ? starts[offset + 1] : end
            return min(max((time - start) / max(stop - start, 0.0001), 0), 1)
        }
    }
}

extension LyricTiming {
    /// How far the lyric clock can be moved, in seconds either way, and how
    /// far one nudge moves it.
    static let offsetRange: ClosedRange<Double> = -0.5...0.5
    static let offsetStep: Double = 0.1

    /// The clock the words follow: the player's own, moved by the listener's
    /// offset so a stream that runs late can still be lined up, and never
    /// before the track's start.
    static func shifted(_ time: Double, by offset: Double) -> Double {
        max(0, time + offset)
    }
}

enum LyricsCache {
    /// The cache format's version. An entry written by an older build can
    /// hold another cut's words — the older fetch took the first search hit —
    /// and those stay out of step for the whole song, so no older entry is
    /// ever reused.
    static let version = 2

    /// The version of the "no lyrics" mark. A mark written before Kugou was a
    /// source would hide words that Kugou can now find, so older marks are
    /// never reused. The mark's name starts with this version, so a sweep can
    /// remove the marks from older builds. Saved lyrics keep `version`, so
    /// they stay cached.
    static let missingVersion = 3

    /// A song with no lyrics is remembered for a week, so playing it again
    /// does not ask the services every time. After that the lookup runs again,
    /// in case the words have since been added.
    static let missingLifetime: TimeInterval = 7 * 24 * 60 * 60

    private static func folder() -> URL {
        let folder = folderURL()
        _ = swept
        return folder
    }

    /// Removes old marks once in a launch, the first time the cache is used.
    private static let swept: Void = sweepOldMarks()

    private static func folderURL() -> URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let folder = base.appendingPathComponent("NotchPlayer/Lyrics", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Deletes "no lyrics" marks whose names are not for the current mark
    /// version.
    static func sweepOldMarks() {
        let current = "\(missingVersion)-"
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folderURL(),
            includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "missing" && !file.lastPathComponent.hasPrefix(current) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    static func url(for key: String) -> URL {
        folder().appendingPathComponent(hash("\(version)\u{1}" + key) + ".json")
    }

    /// The mark for a lookup that found no lyrics. Its extension is not
    /// `.json`, so an older build that only reads lyric files ignores it.
    static func missingURL(for key: String) -> URL {
        folder().appendingPathComponent("\(missingVersion)-" + hash(key) + ".missing")
    }

    static func read(_ key: String) -> [LyricLine]? {
        guard let data = try? Data(contentsOf: url(for: key)) else { return nil }
        return try? JSONDecoder().decode([LyricLine].self, from: data)
    }

    static func write(_ lines: [LyricLine], for key: String) {
        guard let data = try? JSONEncoder().encode(lines) else { return }
        clearMissing(for: key)
        try? data.write(to: url(for: key), options: .atomic)
    }

    /// Whether the last lookup for this song found no lyrics and the mark has
    /// not run out.
    static func isMissing(_ key: String) -> Bool {
        let url = missingURL(for: key)
        guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
              let written = values.contentModificationDate else { return false }
        if Date().timeIntervalSince(written) > missingLifetime {
            try? FileManager.default.removeItem(at: url)
            return false
        }
        return true
    }

    /// Saves a lookup that found no lyrics. Any older lyric file for the song
    /// goes with it, so stale words are not read before the next lookup.
    static func writeMissing(for key: String, now: Date = Date()) {
        try? FileManager.default.removeItem(at: url(for: key))
        let url = missingURL(for: key)
        try? Data().write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: url.path)
    }

    static func clearMissing(for key: String) {
        try? FileManager.default.removeItem(at: missingURL(for: key))
    }

    static func hash(_ string: String) -> String {
        var value: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in string.utf8 {
            value ^= UInt64(byte)
            value = value &* 0x1000_0000_01b3
        }
        return String(value, radix: 16)
    }
}

struct LyricsQuery: Sendable {
    let title: String
    let artist: String
    let filePath: String?
}

enum LyricsSource: String {
    case local, cache, online, netEase, kugou
}

/// Lyrics stored on disk win over the network: a `.lrc` next to a Music file,
/// then `Artist - Title.lrc` (or `Title.lrc`) in the imported folder.
enum LocalLyrics {
    static func find(_ query: LyricsQuery, in folder: String) -> [LyricLine]? {
        if let path = query.filePath, !path.isEmpty {
            let sibling = URL(fileURLWithPath: path)
                .deletingPathExtension()
                .appendingPathExtension("lrc")
            if let lines = read(sibling), !lines.isEmpty { return lines }
        }

        let directory = (folder.isEmpty ? LyricsFolder.defaultURL : URL(fileURLWithPath: folder, isDirectory: true))
            .standardizedFileURL
        let baseNames = [safeName("\(query.artist) - \(query.title)"), safeName(query.title)]
            .filter { !$0.isEmpty }

        for base in baseNames {
            let candidate = directory.appendingPathComponent(base + ".lrc")
            if isInside(candidate, directory), let lines = read(candidate), !lines.isEmpty {
                return lines
            }
        }

        // Case-insensitive match for folders written on case-sensitive disks or
        // with names the exact path could not represent.
        let entries = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        let wanted = Set(baseNames.map { ($0 + ".lrc").lowercased() })
        for entry in entries where wanted.contains(entry.lastPathComponent.lowercased()) {
            if isInside(entry, directory), let lines = read(entry), !lines.isEmpty {
                return lines
            }
        }

        return nil
    }

    /// Track metadata is untrusted; it must never escape the lyrics folder.
    private static func safeName(_ raw: String) -> String {
        raw.replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "..", with: "-")
            .replacingOccurrences(of: "\0", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isInside(_ url: URL, _ directory: URL) -> Bool {
        // Resolve symlinks too, so a link inside the folder cannot point out.
        let base = directory.resolvingSymlinksInPath().standardizedFileURL.path
        let target = url.resolvingSymlinksInPath().standardizedFileURL.path
        return target.hasPrefix(base + "/")
    }

    static func read(_ url: URL) -> [LyricLine]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        guard let text = decode(data) else { return nil }
        let lines = LRC.parse(text)
        return lines.isEmpty ? nil : lines
    }

    static func decode(_ data: Data) -> String? {
        if data.starts(with: [0xFF, 0xFE]) {
            return String(data: Data(data.dropFirst(2)), encoding: .utf16LittleEndian)
        }
        if data.starts(with: [0xFE, 0xFF]) {
            return String(data: Data(data.dropFirst(2)), encoding: .utf16BigEndian)
        }

        // BOM-less UTF-16 is common in Windows-authored LRC files and decodes as
        // UTF-8 with embedded NULs, so detect the NUL pattern first.
        if data.count >= 4 {
            let zeros = data.reduce(0) { $0 + ($1 == 0 ? 1 : 0) }
            if zeros > data.count / 4 {
                var evenZeros = 0
                var oddZeros = 0
                for (index, byte) in data.enumerated() where byte == 0 {
                    if index % 2 == 0 { evenZeros += 1 } else { oddZeros += 1 }
                }
                let encoding: String.Encoding = evenZeros > oddZeros ? .utf16BigEndian : .utf16LittleEndian
                return String(data: data, encoding: encoding)
            }
        }

        var body = data
        if body.starts(with: [0xEF, 0xBB, 0xBF]) {
            body = Data(body.dropFirst(3))
        }
        return String(data: body, encoding: .utf8) ?? String(data: body, encoding: .isoLatin1)
    }
}

@MainActor
final class LyricsService: ObservableObject {
    @Published private(set) var lines: [LyricLine] = []
    @Published private(set) var status: String = ""
    @Published private(set) var source: LyricsSource?
    /// The last lookup finished with no lyrics to show. A cleared service is
    /// waiting for the next lookup, not missing.
    @Published private(set) var missing = false

    private var currentKey = ""
    /// Only the newest request may apply its result, so a slow fetch for the
    /// previous track can never overwrite the one now playing.
    private var token = UUID()

    func clear() {
        currentKey = ""
        token = UUID()
        lines = []
        missing = false
        status = ""
        source = nil
    }

    /// Re-runs the whole lookup for the current track, used when the folder or
    /// the files on disk change while a song is playing. A saved "no lyrics"
    /// mark is dropped, so the services are asked again.
    func reload(for track: Track?, folder: String) async {
        guard let track else { return }
        LyricsCache.clearMissing(for: Self.cacheKey(for: track))
        clear()
        await load(for: track, folder: folder)
    }

    /// The cache name for a track: the same song with the same length finds
    /// the same file on every play and across launches.
    nonisolated static func cacheKey(for track: Track) -> String {
        track.title + "\u{1}" + track.artist + "\u{1}" + String(Int(track.duration.rounded()))
    }

    func load(for track: Track, folder: String) async {
        let key = Self.cacheKey(for: track)
        guard key != currentKey else { return }

        currentKey = key
        let mine = UUID()
        token = mine
        lines = []
        source = nil
        missing = false
        status = "Looking for lyrics…"

        let query = LyricsQuery(title: track.title, artist: track.artist, filePath: track.filePath)
        let local = await Task.detached(priority: .utility) {
            LocalLyrics.find(query, in: folder)
        }.value
        guard token == mine else { return }

        if let local {
            apply(local, from: .local)
            return
        }

        if let cached = LyricsCache.read(key) {
            guard token == mine else { return }
            // Another cut's words run past the end of this track: they are
            // not reused, and the fetch below replaces them.
            if Self.fits(cached, duration: track.duration) {
                apply(cached, from: .cache)
                return
            }
        }

        if LyricsCache.isMissing(key) {
            guard token == mine else { return }
            markMissing()
            return
        }

        let result = await Self.fetch(track: track)
        guard token == mine else { return }

        switch result {
        case .found(let fetched, let source):
            LyricsCache.write(fetched, for: key)
            apply(fetched, from: source)
        case .notFound:
            LyricsCache.writeMissing(for: key)
            markMissing()
        case .unreachable:
            markMissing("Couldn’t reach the lyrics services — this network may block them")
        }
    }

    private func markMissing(_ status: String = "No lyrics for this track") {
        missing = true
        self.status = status
    }

    /// A cached set is only reused while its last line still fits the track:
    /// the words of a longer cut run past the end, and those are out of step
    /// for this one. A shorter cut's words are kept — a long instrumental
    /// outro is not a wrong cut — and `--sync`'s track and last-stamp
    /// numbers name that case instead of guessing at it.
    nonisolated static func fits(_ lines: [LyricLine], duration: Double) -> Bool {
        guard let last = lines.last, duration > 0 else { return true }
        return last.start <= duration + 1
    }

    private func apply(_ lines: [LyricLine], from source: LyricsSource) {
        if lines.isEmpty {
            markMissing()
            return
        }
        self.lines = lines
        self.source = source
        missing = false
        status = ""
    }
}

enum DemoLyrics {
    /// The sample's lines. Debug builds can replace them with an RTL or long
    /// line fixture for a local UI check; a shipping build always uses the
    /// sample.
    static let lines: [LyricLine] = {
        #if DEBUG
        switch ProcessInfo.processInfo.environment["NP_DEMO_FIXTURE"] {
        case "rtl":
            return [
                LyricLine(start: 0.0, text: "אני שומע את השיר"),
                LyricLine(start: 3.0, text: "הלילה נפתח לרווחה"),
                LyricLine(start: 6.0, text: "וכל מילה מגיעה בזמן")
            ]
        case "long":
            let text = "the record turns beneath the stars while every word arrives exactly where it belongs and the night keeps opening wider and wider supercalifragilisticexpialidocious"
            return [
                LyricLine(start: 0.0, text: text),
                LyricLine(start: 6.0, text: text),
                LyricLine(start: 12.0, text: text)
            ]
        default:
            break
        }
        #endif
        return [
            LyricLine(start: 0.0, text: "I keep the record spinning"),
            LyricLine(start: 2.4, text: "under the light of the notch"),
            LyricLine(start: 4.8, text: "every word arrives on time"),
            LyricLine(start: 7.2, text: "and every beat lands"),
            LyricLine(start: 9.6, text: "so play it again"),
            // The longest line the sample ever sings, so the demo shows
            // what a real song's full line looks like in every style.
            LyricLine(
                start: 12.0,
                text: "keep the record spinning under the light of the notch until every word arrives on time"
            )
        ]
    }()
    static let duration: Double = 16.0

    /// The frame a paused preview shows. A still preview samples one moment;
    /// pin it inside a line with revealed words so the frame shows the style
    /// instead of whatever gap the wall clock happens to land in.
    static let previewTime: Double = 4.2
}
