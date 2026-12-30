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

    /// The closest hit, by the rules the catalogues share.
    static func best(of songs: [Song], title: String, artist: String, duration: Double) -> Song? {
        LyricsCatalog.best(of: songs, title: title, artist: artist, duration: duration) {
            ($0.title, $0.artist, $0.duration)
        }
    }

    /// `lrc.lyric` from the lyric endpoint.
    static func lyric(from data: Data) -> String? {
        guard let payload = try? JSONDecoder().decode(LyricPayload.self, from: data),
              let lrc = payload.lrc?.lyric, !lrc.isEmpty else { return nil }
        return lrc
    }

    /// NetEase's words as clean timed lines.
    static func lines(fromLRC lrc: String, duration: Double) -> [LyricLine]? {
        LyricsCatalog.lines(fromLRC: lrc, duration: duration)
    }
}
