import Foundation

/// NetEase Cloud Music's public lyrics API. LRCLIB is the better source, but a
/// network can block it outright (a school or work filter may file it under
/// "shareware") and it misses a few tracks; NetEase carries timed LRC for most
/// of the same catalogue, so the stage still has words to follow.
enum NetEase {
    /// One search hit: the id the lyrics hang off, and what it takes to tell
    /// the studio cut from a live version or a cover.
    struct Song: Equatable {
        let id: Int
        let title: String
        let artist: String
        let duration: Double
    }

    /// `{"result": {"songs": [...]}}`, with `result` null when nothing matches.
    private struct SearchPayload: Decodable {
        struct Result: Decodable { let songs: [Item]? }
        struct Item: Decodable {
            let id: Int
            let name: String
            let duration: Int?
            let artists: [Artist]?
        }
        struct Artist: Decodable { let name: String }
        let result: Result?
    }

    /// `{"lrc": {"lyric": "[00:00.00]…"}}`; `lrc` is absent for instrumentals.
    private struct LyricPayload: Decodable {
        struct Lyrics: Decodable { let lyric: String? }
        let lrc: Lyrics?
    }

    /// Songs only (`type=1`), a handful so the title has something to match.
    static func searchURL(title: String, artist: String) -> URL? {
        var components = URLComponents(string: "https://music.163.com/api/search/get")
        let query = [title, artist].filter { !$0.isEmpty }.joined(separator: " ")
        components?.queryItems = [
            URLQueryItem(name: "s", value: query),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "limit", value: "8")
        ]
        return components?.url
    }

    static func lyricURL(id: Int) -> URL? {
        var components = URLComponents(string: "https://music.163.com/api/song/lyric")
        components?.queryItems = [
            URLQueryItem(name: "os", value: "pc"),
            URLQueryItem(name: "id", value: String(id)),
            URLQueryItem(name: "lv", value: "-1"),
            URLQueryItem(name: "kv", value: "-1"),
            URLQueryItem(name: "tv", value: "-1")
        ]
        return components?.url
    }

    /// A session of its own without cookies or a cache. NetEase's search
    /// answers with a stale hot list instead of the query once its `NMTID`
    /// cookie has been seen in a session, so the fallback must not carry one,
    /// and a cached answer must never outlive the query.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    /// The API wants a Referer from its own site; the shared GET policy turns
    /// both a transport failure and a non-200 answer into an empty answer.
    /// `session` lets a check fail the requests without touching the app's own
    /// cookieless session.
    static func get(_ url: URL, session: URLSession? = nil) async -> Data? {
        if case .data(let data) = await LyricsHTTP.get(
            url,
            timeout: 10,
            referer: "https://music.163.com/",
            session: session ?? Self.session,
            cachePolicy: .reloadIgnoringLocalCacheData
        ) {
            return data
        }
        return nil
    }

    static func songs(from data: Data) -> [Song] {
        guard let payload = try? JSONDecoder().decode(SearchPayload.self, from: data),
              let items = payload.result?.songs else { return [] }
        return items.compactMap { item in
            let artist = item.artists?.map(\.name).joined(separator: ", ") ?? ""
            guard !artist.isEmpty else { return nil }
            return Song(
                id: item.id,
                title: item.name,
                artist: artist,
                duration: Double(item.duration ?? 0) / 1000
            )
        }
    }

    /// The closest hit: the title has to match (an exact title beats a version
    /// of it), the artist has to be the same one when it is known, and then
    /// the running time breaks the tie between the studio cut and live versions.
    static func best(of songs: [Song], title: String, artist: String, duration: Double) -> Song? {
        let wantedTitle = normalised(title)
        let wantedBase = baseTitle(title)
        let wantedAct = act(artist)
        guard !wantedBase.isEmpty else { return nil }

        return songs
            .compactMap { song -> (score: Int, song: Song)? in
                let name = normalised(song.title)
                guard !name.isEmpty else { return nil }
                // Another artist's words are worse than no words: when the
                // playing artist is known, only their rendition may match.
                // A stage name and a full name are one act; a tribute band is not.
                if !wantedAct.isEmpty {
                    let songAct = act(song.artist)
                    let extras = songAct.symmetricDifference(wantedAct)
                    guard songAct.isSubset(of: wantedAct) || wantedAct.isSubset(of: songAct),
                          extras.isDisjoint(with: derivative) else { return nil }
                }
                let titleScore: Int
                if name == wantedTitle {
                    titleScore = 4
                } else if baseTitle(song.title) == wantedBase {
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
                if duration > 0, song.duration > 0 {
                    // The running time tells the studio cut from a live
                    // version: the closer a hit is to what is playing, the
                    // more it is that recording, so one thirty seconds off
                    // cannot win.
                    score += max(0, 4 - Int(abs(song.duration - duration).rounded()))
                }
                return (score, song)
            }
            .max { $0.score < $1.score }?
            .song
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

    /// Full-width and typographic forms that NetEase entries mix in.
    private static let wide: [Character: Character] = [
        "（": "(", "）": ")", "【": "[", "】": "]",
        "–": "-", "—": "-", "－": "-", "‑": "-"
    ]

    /// `lrc.lyric` from the lyric endpoint.
    static func lyric(from data: Data) -> String? {
        guard let payload = try? JSONDecoder().decode(LyricPayload.self, from: data),
              let lrc = payload.lrc?.lyric, !lrc.isEmpty else { return nil }
        return lrc
    }

    /// Lyrics without the credits NetEase puts at the top and without its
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
