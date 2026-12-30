import Foundation

/// The rules both fallback catalogues share: match a song record against the
/// track that is playing, and turn a service's LRC into clean timed lines.
enum LyricsCatalog {
    /// The index of the closest hit, or nil when none is the playing song.
    /// The title has to match (an exact title beats a version of it), the
    /// artist has to be the same act when it is known, and then the running
    /// time breaks the tie between the studio cut and live versions.
    static func best<Item>(
        of items: [Item],
        title: String,
        artist: String,
        duration: Double,
        fields: (Item) -> (title: String, artist: String, duration: Double)
    ) -> Item? {
        items
            .compactMap { item -> (score: Int, item: Item)? in
                let hit = fields(item)
                return score(
                    title: hit.title,
                    artist: hit.artist,
                    duration: hit.duration,
                    wantedTitle: title,
                    wantedArtist: artist,
                    wantedDuration: duration
                ).map { (score: $0, item: item) }
            }
            .max { $0.score < $1.score }?
            .item
    }

    private static func score(
        title: String,
        artist: String,
        duration: Double,
        wantedTitle: String,
        wantedArtist: String,
        wantedDuration: Double
    ) -> Int? {
        let wantedName = normalised(wantedTitle)
        let wantedBase = baseTitle(wantedTitle)
        let wantedAct = act(wantedArtist)
        guard !wantedBase.isEmpty else { return nil }

        let name = normalised(title)
        guard !name.isEmpty else { return nil }
        // Another artist's words are worse than no words: when the
        // playing artist is known, only their rendition may match.
        // A stage name and a full name are one act; a tribute band is not.
        if !wantedAct.isEmpty {
            let songAct = act(artist)
            let extras = songAct.symmetricDifference(wantedAct)
            guard songAct.isSubset(of: wantedAct) || wantedAct.isSubset(of: songAct),
                  extras.isDisjoint(with: derivative) else { return nil }
        }
        let titleScore: Int
        if name == wantedName {
            titleScore = 4
        } else if baseTitle(title) == wantedBase {
            // "(Live)", "- Remastered" and "(feat. …)" are versions
            // of the same song; "Sucker Punch" is a different one.
            titleScore = 3
        } else {
            return nil
        }
        var score = titleScore
        if !wantedAct.isEmpty {
            score += 2
        }
        if wantedDuration > 0, duration > 0 {
            // The running time tells the studio cut from a live
            // version: the closer a hit is to what is playing, the
            // more it is that recording, so one thirty seconds off
            // cannot win.
            score += max(0, 4 - Int(abs(duration - wantedDuration).rounded()))
        }
        return score
    }

    /// Lyrics without the credits a catalogue puts at the top and without its
    /// "no lyrics" placeholders. A timed LRC keeps its own timings; plain text
    /// (some entries have no timings) is spread across the track by line length.
    static func lines(fromLRC lrc: String, duration: Double) -> [LyricLine]? {
        let timed = LRC.parse(lrc).filter { usable($0.text) }
        if !timed.isEmpty { return timed }

        let plain = lrc
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { text in
                guard !text.isEmpty, !(text.hasPrefix("[") && text.hasSuffix("]")) else { return false }
                return usable(text)
            }
        guard !plain.isEmpty else { return nil }

        let lead = duration > 0 ? duration * 0.02 : 0
        let span = duration > 0 ? duration * 0.96 : Double(plain.count) * 4
        let weights = plain.map { Double($0.count) }
        let total = weights.reduce(0, +)
        var start = lead
        return zip(plain, weights).map { text, weight in
            let line = LyricLine(start: start, text: text)
            start += span * (weight / max(total, 1))
            return line
        }
    }

    private static func usable(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        guard text != "暂无歌词", !text.contains("纯音乐") else { return false }
        return !isCredit(text)
    }

    /// `作词 : …`, `作曲 : …`, `Lyrics by: …` and friends are credits, not the
    /// song; they share the shape of a label, a colon and a value.
    private static func isCredit(_ text: String) -> Bool {
        let lower = text.lowercased()
        guard lower.contains(":") || lower.contains("：") else { return false }
        let credits = [
            "作词", "作曲", "编曲", "制作", "混音", "母带", "和声", "监制",
            "lyrics", "composed", "composer", "producer", "arranged", "written by"
        ]
        return credits.contains { lower.contains($0) }
    }

    /// The title without a version tag. Wide punctuation and typographic
    /// dashes vary by entry ("Sucker（Live）", "Sucker – Remastered"), so
    /// fold them before cutting; "Sucker Punch" keeps its own title.
    private static func baseTitle(_ text: String) -> String {
        var bare = String(text.map { wide[$0] ?? $0 })
        if let index = bare.firstIndex(where: { $0 == "(" || $0 == "[" }) {
            bare = String(bare[..<index])
        }
        if let dash = bare.range(of: " - ") {
            bare = String(bare[..<dash.lowerBound])
        }
        return normalised(bare)
    }

    /// Full-width and typographic forms that catalogue entries mix in.
    private static let wide: [Character: Character] = [
        "（": "(", "）": ")", "【": "[", "】": "]",
        "–": "-", "—": "-", "－": "-", "‑": "-"
    ]

    /// The act's names without join words and in any order: "Simon &
    /// Garfunkel" and "Simon and Garfunkel" are one act, and a duet's
    /// artists are the same handful of names in either order.
    private static func act(_ text: String) -> Set<String> {
        let words = normalised(text).split(separator: " ").map(String.init)
        let joins: Set<String> = ["and", "feat", "featuring", "with", "the", "vs", "x"]
        let names = Set(words.filter { !joins.contains($0) })
        return names.isEmpty ? Set(words) : names
    }

    /// Words a rendition adds to an act: "Jonas Brothers Tribute" is a
    /// different act, while "Beyoncé Knowles" is the same one.
    private static let derivative: Set<String> = [
        "tribute", "cover", "karaoke", "instrumental", "orchestra", "remix", "live"
    ]

    /// Case, accents, full-width forms, script and punctuation are noise when
    /// matching a search hit against the playing track. A hyphen joins two
    /// words — "Jay-Z" is "Jay Z" — and a traditional name is the simplified
    /// one, so "周杰倫" is "周杰伦".
    private static func normalised(_ text: String) -> String {
        let simplified = text.applyingTransform(
            StringTransform(rawValue: "Traditional-Simplified"),
            reverse: false
        ) ?? text
        let folded = simplified
            .folding(options: [.diacriticInsensitive, .widthInsensitive], locale: .current)
            .lowercased()
        let cleaned = folded.unicodeScalars.reduce(into: "") { result, scalar in
            if CharacterSet.alphanumerics.contains(scalar) {
                result.unicodeScalars.append(scalar)
            } else if separators.contains(scalar) || CharacterSet.whitespaces.contains(scalar) {
                result.append(" ")
            }
        }
        return cleaned.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Punctuation that stands between words rather than inside one.
    private static let separators = CharacterSet(charactersIn: "-–—－‑&+/|·、，。：;（）()[]【】")
}
