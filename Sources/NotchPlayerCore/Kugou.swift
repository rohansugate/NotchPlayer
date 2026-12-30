import Foundation

/// Kugou Music's public lyrics API. The last fallback: LRCLIB can be blocked
/// and NetEase misses a few tracks, while Kugou carries timed LRC for much of
/// its own catalogue too.
enum Kugou {
    /// One search hit: the hash the lyrics search hangs off, and what it takes
    /// to tell the studio cut from a live version or a cover.
    struct Song: Equatable {
        let hash: String
        let title: String
        let artist: String
        let duration: Double
    }

    /// One lyric candidate: the id and key the download needs.
    struct Candidate: Equatable {
        let id: String
        let accessKey: String
    }

    /// `{"data": {"info": [...]}}`, with `data` null when nothing matches.
    private struct SearchPayload: Decodable {
        struct Body: Decodable { let info: [Item]? }
        struct Item: Decodable {
            let hash: String?
            let songname: String?
            let singername: String?
            let duration: Int?
        }
        let data: Body?
    }

    /// `{"candidates": [{"id": "…", "accesskey": "…"}]}`.
    private struct CandidatePayload: Decodable {
        struct Item: Decodable {
            let id: String?
            let accesskey: String?
        }
        let candidates: [Item]?
    }

    /// `{"status": 200, "content": "<base64 LRC>"}`.
    private struct DownloadPayload: Decodable {
        let status: Int?
        let content: String?
    }

    /// Builds one API address from its query pairs.
    private static func url(_ base: String, _ query: [(name: String, value: String)]) -> URL? {
        var components = URLComponents(string: base)
        components?.queryItems = query.map { URLQueryItem(name: $0.name, value: $0.value) }
        return components?.url
    }

    /// Songs only, a handful so the title has something to match. The search
    /// returns each hit's running time in seconds.
    static func searchURL(title: String, artist: String) -> URL? {
        let query = [title, artist].filter { !$0.isEmpty }.joined(separator: " ")
        return url("https://mobiles.kugou.com/api/v3/search/song", [
            ("format", "json"),
            ("keyword", query),
            ("page", "1"),
            ("pagesize", "8"),
            ("showtype", "1")
        ])
    }

    /// The lyric candidates for one song hash; the duration is in seconds.
    static func lyricSearchURL(hash: String, duration: Double) -> URL? {
        url("https://krcs.kugou.com/search", [
            ("ver", "1"),
            ("man", "yes"),
            ("client", "mobi"),
            ("keyword", ""),
            ("duration", String(Int(duration.rounded()))),
            ("hash", hash)
        ])
    }

    /// The download for one candidate, asked for plain LRC in UTF-8.
    static func downloadURL(id: String, accessKey: String) -> URL? {
        url("https://lyrics.kugou.com/download", [
            ("ver", "1"),
            ("client", "pc"),
            ("id", id),
            ("accesskey", accessKey),
            ("fmt", "lrc"),
            ("charset", "utf8")
        ])
    }

    /// A session of its own without cookies or a cache, so a cached answer
    /// never outlives the query.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    /// The shared GET policy turns both a transport failure and a non-200
    /// answer into an empty answer. `session` lets a check fail the requests
    /// without touching the app's own session.
    static func get(_ url: URL, session: URLSession? = nil) async -> Data? {
        if case .data(let data) = await LyricsHTTP.get(
            url,
            timeout: 10,
            session: session ?? Self.session,
            cachePolicy: .reloadIgnoringLocalCacheData
        ) {
            return data
        }
        return nil
    }

    static func songs(from data: Data) -> [Song] {
        guard let payload = try? JSONDecoder().decode(SearchPayload.self, from: data),
              let items = payload.data?.info else { return [] }
        return items.compactMap { item in
            guard let hash = item.hash, !hash.isEmpty,
                  let title = item.songname, !title.isEmpty,
                  let artist = item.singername, !artist.isEmpty else { return nil }
            return Song(
                hash: hash,
                title: title,
                artist: artist,
                duration: Double(item.duration ?? 0)
            )
        }
    }

    /// The closest hit, by the rules the catalogues share.
    static func best(of songs: [Song], title: String, artist: String, duration: Double) -> Song? {
        LyricsCatalog.best(of: songs, title: title, artist: artist, duration: duration) {
            ($0.title, $0.artist, $0.duration)
        }
    }

    /// The first lyric candidate that carries both an id and a key; the
    /// download needs both.
    static func candidate(from data: Data) -> Candidate? {
        guard let payload = try? JSONDecoder().decode(CandidatePayload.self, from: data) else { return nil }
        return payload.candidates?.compactMap { item -> Candidate? in
            guard let id = item.id, !id.isEmpty,
                  let accessKey = item.accesskey, !accessKey.isEmpty else { return nil }
            return Candidate(id: id, accessKey: accessKey)
        }.first
    }

    /// The base64 download decoded as LRC text.
    static func lyric(from data: Data) -> String? {
        guard let payload = try? JSONDecoder().decode(DownloadPayload.self, from: data),
              payload.status == 200,
              let content = payload.content,
              let bytes = Data(base64Encoded: content, options: .ignoreUnknownCharacters),
              let text = String(data: bytes, encoding: .utf8),
              !text.isEmpty else { return nil }
        return text
    }
}
