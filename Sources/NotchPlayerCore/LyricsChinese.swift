import Foundation
import NaturalLanguage

/// How a Chinese line is cut into stars: the function-word rule that ends a
/// phrase where a singer breathes, the system's dictionary as a repair for the
/// clauses the cap has to break, and the one-character join that keeps a lone
/// character off the card. The rule, the loop that applies it, the join, the
/// repair and the comparison they were chosen on live together, so the Chinese
/// cut has one owner.
enum ChineseCut {
    /// The Chinese function words that end a phrase the way a Japanese
    /// particle does: 的 and the aspect markers, the sentence-final marks,
    /// and the coverb and copula that close a clause (在, 是). 过 is left out
    /// because it is as often a verb of its own (过马路), which a cut would
    /// strand on the card.
    private static let functionWords: Set<Character> = [
        "的", "了", "着", "吗", "呢", "吧", "啊", "呀", "在", "是"
    ]

    /// The characters that make one word with the function word before them,
    /// so a cut never lands inside 了解, 了不起, 着急, 着火, 在乎 or 呢喃.
    private static let compounds: [Character: Set<Character>] = [
        "了": ["解", "不", "结", "如", "却"],
        "着": ["急", "火", "手", "眼", "落"],
        "在": ["乎", "意", "线", "于", "下"],
        "呢": ["喃"]
    ]

    /// The function words that open a phrase: a word left on its own at a
    /// phrase's start takes the word after it (在|雨中 → 在雨中).
    private static let openingWords: Set<Character> = ["在", "是"]

    /// The characters that open a word and never end one: 每 begins 每个,
    /// 每天, 每次, so a phrase cut after it lands inside that word.
    private static let prefixes: Set<Character> = ["每"]

    /// The characters that usually start a clause (the negative, adverbs, a
    /// pronoun), so a phrase ending on one is not a phrase: 十年之前我不 is
    /// a line cut before 认识, while 转眼就只剩下 is not.
    private static let clauseOpeners: Set<Character> = [
        "不", "没", "别", "很", "最", "都", "就", "也", "才", "还", "又", "再",
        "只", "会", "能", "要", "想", "让", "把", "被", "给", "我", "你", "他", "她", "它", "谁"
    ]

    /// A Chinese run's final words: each clause cut by the rule, with the
    /// dictionary's cut where the cap had to break one, joined so no character
    /// stands alone on the card.
    static func words(of run: String) -> [String] {
        joining(clauses(of: run).flatMap(cut))
    }

    #if DEBUG
    /// The rule's own cut, with no dictionary: the column the corpus records
    /// so the comparison that chose this cut can be reproduced. The checks are
    /// the only caller, so it never ships.
    static func ruleWords(of run: String) -> [String] {
        joining(clauses(of: run).flatMap(rulePhrases))
    }
    #endif

    // MARK: - The join

    /// A run's words after the one-character join: a bracket or an opening
    /// function word belongs to the word after it (君は|(走る), 在|雨中),
    /// never to the word before, and any other lone character joins the word
    /// before it.
    static func joining(_ words: [String]) -> [String] {
        finished(joined([], with: words))
    }

    /// Whether a lone character belongs to the word after it: a bracket, or an
    /// opening function word (在, 是).
    private static func opens(_ character: Character) -> Bool {
        LyricScript.opens(character) || openingWords.contains(character)
    }

    /// The words after the joins: an opening word left at the very end has
    /// no word after it and joins the word before it, and a closing mark at
    /// the very start has no word before it and opens the word after it.
    static func finished(_ words: [String]) -> [String] {
        var words = words
        if words.count > 1, let last = words.last, last.count == 1,
           let mark = last.first, opens(mark) {
            words.removeLast()
            words[words.count - 1] += last
        }
        return openingMark(words)
    }

    /// A closing mark at the very start opens the word after it rather than
    /// standing on the card as a star.
    private static func openingMark(_ words: [String]) -> [String] {
        guard words.count > 1, words[0].count == 1,
              let mark = words[0].first, LyricScript.isPunctuation(mark) else {
            return words
        }
        var words = words
        words[0] = words.removeFirst() + words[0]
        return words
    }

    /// Joins a run's words onto the line so far: the line's one-character
    /// join, applied a run at a time. A Chinese run's words are already final,
    /// so the join only changes them where the run starts on a lone character
    /// or the run before it ends on an opening word — the seam. A Japanese
    /// run's phrases are joined here, as the line is assembled.
    static func joined(_ words: [String], with next: [String]) -> [String] {
        var words = words
        var index = 0
        if let last = words.last, last.count == 1, let mark = last.first, opens(mark),
           let first = next.first {
            words[words.count - 1] = last + first
            index = 1
        }
        while index < next.count {
            let word = next[index]
            if word.count == 1, let mark = word.first, opens(mark) {
                if index + 1 < next.count {
                    words.append(word + next[index + 1])
                    index += 2
                } else {
                    // The word it opens is in the next run.
                    words.append(word)
                    index += 1
                }
                continue
            }
            if word.count == 1, !words.isEmpty {
                words[words.count - 1] += word
            } else {
                words.append(word)
            }
            index += 1
        }
        return words
    }

    /// A run split where the cutter flushes: a closing mark ends its clause,
    /// and a bracket opens the next one.
    private static func clauses(of run: String) -> [String] {
        var clauses: [String] = []
        var current = ""
        for character in run {
            if LyricScript.opens(character) {
                if !current.isEmpty {
                    clauses.append(current)
                    current = ""
                }
                current.append(character)
            } else {
                current.append(character)
                if LyricScript.isPunctuation(character) {
                    clauses.append(current)
                    current = ""
                }
            }
        }
        if !current.isEmpty { clauses.append(current) }
        return clauses
    }

    /// A clause's words: the rule's, and the dictionary's where the cap broke
    /// the rule's; neither leaves a phrase ending on a prefix (每). One pass
    /// over the clause, with the marks kept where the cutter keeps them: a
    /// bracket opens the first word, a closing mark ends the last.
    private static func cut(_ clause: String) -> [String] {
        let marks = splitMarks(clause)
        guard !marks.clause.isEmpty else { return [clause] }
        let rule = healingPrefixes(joining(rulePhrases(of: marks.clause)), in: marks.clause)
        guard !rule.isEmpty else { return [clause] }
        var words = rule
        if needsRepair(rule) {
            let candidate = ChineseDictionary.words(of: marks.clause)
            if adopts(candidate, over: rule, in: marks.clause) { words = candidate }
        }
        words[0] = marks.leading + words[0]
        words[words.count - 1] += marks.trailing
        return words
    }

    /// A clause's opening marks and closing mark, and the bare clause between
    /// them.
    private struct Marks {
        let leading: String
        let clause: String
        let trailing: String
    }

    private static func splitMarks(_ clause: String) -> Marks {
        let characters = Array(clause)
        var from = 0
        var to = characters.count
        var leading = ""
        var trailing = ""
        while from < to, LyricScript.isPunctuation(characters[from]) {
            leading.append(characters[from])
            from += 1
        }
        while to > from, LyricScript.isPunctuation(characters[to - 1]) {
            trailing = String(characters[to - 1]) + trailing
            to -= 1
        }
        return Marks(leading: leading, clause: String(characters[from..<to]), trailing: trailing)
    }

    /// The character rule for one clause: cut after a closing mark and after a
    /// function word, so 你是我的眼 keeps 你是|我的眼, and at the cap, after
    /// its last function word where the phrase has one (你是|我的眼, not
    /// 你是我的|眼). A character past the cap joins the phrase before it.
    private static func rulePhrases(of clause: String) -> [String] {
        let characters = Array(clause)
        let cap = LyricScript.phraseLimit
        var words: [String] = []
        var group = ""

        func flush() {
            guard !group.isEmpty else { return }
            words.append(group)
            group = ""
        }

        /// Cuts a phrase that has reached the cap after its last function
        /// word, so the cut lands where a singer breathes rather than inside
        /// a word; a mark in the first half of the phrase is part of the word
        /// (了解|我), not a seam.
        func cutAtCap() {
            let phrase = Array(group)
            if let last = phrase.indices.last(where: { endsPhrase(at: $0, in: phrase) }),
               last > 0, last >= phrase.count / 2 {
                words.append(String(phrase[...last]))
                group = String(phrase[(last + 1)...])
            } else {
                flush()
            }
        }

        for (index, character) in characters.enumerated() {
            if LyricScript.isPunctuation(character) {
                if LyricScript.opens(character) {
                    // A bracket belongs to the word it opens.
                    flush()
                    group = String(character)
                } else {
                    group.append(character)
                    flush()
                }
                continue
            }

            if !group.isEmpty, group.count >= cap {
                cutAtCap()
            }
            group.append(character)

            // A function word closes its phrase whatever follows
            // (你是|我的眼), unless it carries into a compound (了解, 在乎).
            if endsPhrase(at: index, in: characters) {
                flush()
            }
        }
        flush()
        return words
    }

    /// Whether the character at `index` ends a phrase: a function word, unless
    /// it carries into a compound word (了解, 在乎).
    private static func endsPhrase(at index: Int, in characters: [Character]) -> Bool {
        let character = characters[index]
        guard functionWords.contains(character) else { return false }
        guard let next = compounds[character], index + 1 < characters.count else {
            return true
        }
        return !next.contains(characters[index + 1])
    }

    // MARK: - The cap

    /// Whether a cut is what the cap left behind: a word past the
    /// one-character join, or a word of exactly the limit that is not a
    /// finished phrase. 我在人民广场吃着 and 我心中最美的 are whole phrases
    /// the cap happened to end on 着 or 的, so they are not broken, while
    /// 十年之前我不 and 因为爱情不会 are.
    private static func needsRepair(_ words: [String]) -> Bool {
        for (index, word) in words.enumerated() {
            if word.count > LyricScript.phraseLimit + 1 { return true }
            guard word.count == LyricScript.phraseLimit, index < words.count - 1,
                  let last = word.last, !functionWords.contains(last) else {
                continue
            }
            return true
        }
        return false
    }

    /// Whether the dictionary's cut of a clause beats the rule's: it is never
    /// a phrase smaller, and grows by one phrase only to heal a cut that
    /// landed inside a word.
    private static func adopts(_ candidate: [String], over rule: [String], in clause: String) -> Bool {
        guard !candidate.isEmpty else { return false }
        if rule.contains(where: { $0.count > LyricScript.phraseLimit + 1 }) { return true }
        if candidate.count < rule.count { return true }
        if candidate.count == rule.count {
            // Same number of stars: take the dictionary's words unless they
            // end a phrase on an opener (转眼就只|剩下…) where the rule does
            // not — a cut there is in the middle of a clause either way.
            return tears(rule, in: clause) || midClauseCuts(candidate) <= midClauseCuts(rule)
        }
        return candidate.count == rule.count + 1 && tears(rule, in: clause)
    }

    /// How many of a cut's phrases end on a clause opener.
    private static func midClauseCuts(_ words: [String]) -> Int {
        words.dropLast().reduce(0) { count, word in
            guard let last = word.last, clauseOpeners.contains(last) else { return count }
            return count + 1
        }
    }

    /// Whether a cut of these words lands inside one of the tokenizer's own
    /// words, which is the tear the dictionary is asked to undo.
    private static func tears(_ words: [String], in clause: String) -> Bool {
        let ends = ChineseDictionary.ends(of: clause)
        var at = 0
        for word in words {
            at += word.count
            if at < clause.count, !ends.contains(at) { return true }
        }
        return false
    }

    // MARK: - The prefix

    /// A cut never tears a word at a prefix: when the boundary after 每 is
    /// not one of the dictionary's own word ends (每|个, 每|天), the prefix
    /// moves to the next word, and that word is cut at the dictionary's own
    /// end where it passes the cap. A boundary the dictionary ends a word on
    /// is not a tear (每每, 每次|每), so the cut stays there. The rule itself
    /// is left alone; this only heals the cut the card is given.
    private static func healingPrefixes(_ words: [String], in clause: String) -> [String] {
        var words = words
        var ends: Set<Int>?
        var index = 0
        while index + 1 < words.count {
            let word = words[index]
            guard word.count > 1, let prefix = word.last, prefixes.contains(prefix) else {
                index += 1
                continue
            }
            let start = words[..<index].reduce(0) { $0 + $1.count } + word.count - 1
            let boundary = ends ?? ChineseDictionary.ends(of: clause)
            ends = boundary
            guard !boundary.contains(start + 1) else {
                index += 1
                continue
            }
            let grown = String(prefix) + words[index + 1]
            let split: [String]
            if grown.count > LyricScript.phraseLimit,
               let at = prefixCut(of: grown, at: start, ends: boundary) {
                split = [String(grown.prefix(at)), String(grown.dropFirst(at))]
            } else {
                split = [grown]
            }
            words[index] = String(word.dropLast())
            words.replaceSubrange((index + 1)...(index + 1), with: split)
            index += 1
        }
        return words
    }

    /// Where to split a word a prefix opened: the last dictionary word end
    /// that fits the cap and leaves the prefix a word of its own.
    private static func prefixCut(of word: String, at start: Int, ends: Set<Int>) -> Int? {
        let limit = start + LyricScript.phraseLimit
        return ends.filter { $0 > start + 1 && $0 < start + word.count && $0 <= limit }
            .max()
            .map { $0 - start }
    }
}

/// Chinese word boundaries, asked of the system's tokenizer when the particle
/// rule has to break a clause the cap cannot fit. The tokenizer is shared and
/// every answer is kept: a line is cut on each frame it is shown, and one song
/// asks the same lines over and over.
enum ChineseDictionary {
    /// The length the tokenizer's words are grouped into — a phrase a singer
    /// breathes in (十年之前, 我不认识你). Its words alone are too short for a
    /// star (十, 年, 我, 不); four characters is long enough for a phrase and
    /// short enough for the card.
    static let groupLimit = 4

    /// The characters that end the word before them: 我的, 说过了.
    private static let particles: Set<Character> = ["的", "了", "着", "吗", "呢", "吧", "啊", "呀"]

    /// A clause's words: the tokenizer's tokens grouped into phrases, with a
    /// particle always ending the phrase it meets.
    static func words(of clause: String) -> [String] {
        group(tokens(of: clause))
    }

    /// Where the tokenizer's own words end, counted in characters from the
    /// clause's start. A cut anywhere else lands inside a word, which is what
    /// the repair exists to undo.
    static func ends(of clause: String) -> Set<Int> {
        var ends: Set<Int> = []
        var at = 0
        for token in tokens(of: clause) {
            at += token.count
            ends.insert(at)
        }
        return ends
    }

    private static func group(_ tokens: [String]) -> [String] {
        var words: [String] = []
        var phrase = ""
        for token in tokens {
            if token.count == 1, let first = token.first, particles.contains(first) {
                if !phrase.isEmpty {
                    phrase += token
                } else if var previous = words.popLast() {
                    previous += token
                    words.append(previous)
                } else {
                    phrase = token
                }
                continue
            }
            if phrase.isEmpty {
                phrase = token
            } else if phrase.count + token.count <= groupLimit {
                phrase += token
            } else {
                words.append(phrase)
                phrase = token
            }
        }
        if !phrase.isEmpty { words.append(phrase) }
        // A phrase of one character is not a star: it joins the phrase before
        // it, so the dictionary never leaves a character alone on the card.
        var joined: [String] = []
        for word in words {
            if word.count == 1, var previous = joined.popLast() {
                previous += word
                joined.append(previous)
            } else {
                joined.append(word)
            }
        }
        return joined
    }

    // MARK: - Tokenizer

    /// One tokenizer for the app, used one clause at a time, with its answers
    /// kept so a line on screen costs a dictionary lookup, not a parse.
    private static let lock = NSLock()
    private static let tokenizer = NLTokenizer(unit: .word)
    private static var memo: [String: [String]] = [:]
    private static let memoLimit = 512

    private static func tokens(of clause: String) -> [String] {
        guard !clause.isEmpty else { return [] }
        if let kept = kept(clause) { return kept }
        let tokens = tokenize(clause)
        keep(tokens, for: clause)
        return tokens
    }

    private static func tokenize(_ clause: String) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        tokenizer.string = clause
        var tokens: [String] = []
        tokenizer.enumerateTokens(in: clause.startIndex..<clause.endIndex) { range, _ in
            tokens.append(String(clause[range]))
            return true
        }
        return tokens
    }

    private static func kept(_ clause: String) -> [String]? {
        lock.lock()
        defer { lock.unlock() }
        return memo[clause]
    }

    private static func keep(_ tokens: [String], for clause: String) {
        lock.lock()
        defer { lock.unlock() }
        if memo.count >= memoLimit { memo.removeAll(keepingCapacity: true) }
        memo[clause] = tokens
    }
}
