import Foundation

/// The one GET policy for every lyrics service: the app's agent, a timeout,
/// the caller's cache policy, an optional referer and the 200 check in one
/// place.
enum LyricsHTTP {
    enum Result {
        /// The service answered 200 with a body.
        case data(Data)
        /// The service answered, but not with 200.
        case refused
        /// The request never reached the service.
        case transport
    }

    static func get(
        _ url: URL,
        timeout: TimeInterval,
        referer: String? = nil,
        session: URLSession,
        cachePolicy: URLRequest.CachePolicy = .useProtocolCachePolicy
    ) async -> Result {
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.cachePolicy = cachePolicy
        request.setValue("NotchPlayer/0.1 (local build)", forHTTPHeaderField: "User-Agent")
        if let referer {
            request.setValue(referer, forHTTPHeaderField: "Referer")
        }
        do {
            let (data, response) = try await session.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return .refused }
            return .data(data)
        } catch {
            return .transport
        }
    }
}

extension LyricsService {
    enum FetchResult {
        case found([LyricLine], LyricsSource)
        case notFound
        case unreachable
    }

    /// A fallback service's answer when the earlier services did not have the
    /// lyrics: the words (timed, or spread across the track), no lyrics, or
    /// no answer at all.
    enum FallbackResult {
        case found([LyricLine])
        case none
        case unreachable

        /// Whether the service answered at all, even without lyrics.
        var answered: Bool {
            if case .unreachable = self { return false }
            return true
        }
    }

    /// One search hit: its words, and its running time, which tells the
    /// studio cut from a live version or a remaster.
    struct LRCPayload: Decodable {
        let syncedLyrics: String?
        let duration: Double?

        /// Enhanced LRC stamps every word itself. A line-timed hit still works,
        /// but the app has to estimate its words; when both cuts are close to
        /// the track, the one that knows each word is the one to keep.
        var hasWordStamps: Bool {
            guard let syncedLyrics else { return false }
            return syncedLyrics.range(
                of: #"<\d{1,3}:\d{1,2}(?:[.:]\d{1,3})?>"#,
                options: .regularExpression
            ) != nil
        }
    }

    /// The timed hit whose running time is closest to the track's: a search
    /// answers with every version of the song, and another cut's words run
    /// out of step with this one. A hit without words never wins, and one
    /// without a time sorts last. A word-stamped hit within two seconds of the
    /// closest line-timed one wins, because its own cues are exact.
    nonisolated static func closest(of payloads: [LRCPayload], duration: Double) -> LRCPayload? {
        let timed = payloads.filter { $0.syncedLyrics?.isEmpty == false }
        let nearest = timed.min {
            distance($0.duration, to: duration) < distance($1.duration, to: duration)
        }
        guard let nearest else { return nil }

        let nearestDistance = distance(nearest.duration, to: duration)
        let worded = timed
            .filter(\.hasWordStamps)
            .min { distance($0.duration, to: duration) < distance($1.duration, to: duration) }
        guard let worded else { return nearest }
        let wordedDistance = distance(worded.duration, to: duration)
        guard wordedDistance.isFinite,
              wordedDistance <= nearestDistance + 2.0 else {
            return nearest
        }
        return worded
    }

    private nonisolated static func distance(_ hit: Double?, to duration: Double) -> Double {
        guard let hit, hit > 0, duration > 0 else { return .greatestFiniteMagnitude }
        return abs(hit - duration)
    }

    /// LRCLIB first, then NetEase, then Kugou. `session` is the one LRCLIB's
    /// requests run in, and `netEaseSession` and `kugouSession` the ones the
    /// fallbacks run in, so a harness can fail each and prove every branch.
    nonisolated static func fetch(
        track: Track,
        session: URLSession = .shared,
        netEaseSession: URLSession? = nil,
        kugouSession: URLSession? = nil
    ) async -> FetchResult {
        guard !track.title.isEmpty, !track.artist.isEmpty else { return .notFound }

        // Whether LRCLIB answered at all: a service that answered is reachable
        // even when one of the two requests did not reach it.
        var answered = false

        func lines(from data: Data) -> [LyricLine]? {
            guard let payload = try? JSONDecoder().decode(LRCPayload.self, from: data),
                  let synced = payload.syncedLyrics else { return nil }
            let parsed = LRC.parse(synced)
            return parsed.isEmpty ? nil : parsed
        }

        func attempt(_ url: URL) async -> [LyricLine]? {
            switch await LyricsHTTP.get(url, timeout: 12, session: session) {
            case .data(let data):
                answered = true
                return lines(from: data)
            case .refused:
                answered = true
                return nil
            case .transport:
                return nil
            }
        }

        var components = URLComponents(string: "https://lrclib.net/api/get")
        components?.queryItems = [
            URLQueryItem(name: "artist_name", value: track.artist),
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "duration", value: String(Int(track.duration.rounded())))
        ]
        if let url = components?.url, let parsed = await attempt(url) {
            return .found(parsed, .online)
        }

        // LRCLIB's timed lookup requires the duration within 2 seconds, so a
        // one-second mismatch falls back to a plain search.
        var search = URLComponents(string: "https://lrclib.net/api/search")
        search?.queryItems = [
            URLQueryItem(name: "artist_name", value: track.artist),
            URLQueryItem(name: "track_name", value: track.title)
        ]
        if let url = search?.url {
            switch await LyricsHTTP.get(url, timeout: 12, session: session) {
            case .data(let data):
                answered = true
                if let payloads = try? JSONDecoder().decode([LRCPayload].self, from: data),
                   let match = closest(of: payloads, duration: track.duration),
                   let synced = match.syncedLyrics {
                    let parsed = LRC.parse(synced)
                    if !parsed.isEmpty { return .found(parsed, .online) }
                }
            case .refused:
                answered = true
            case .transport:
                break
            }
        }

        // LRCLIB is the better source, but a network can block it outright and
        // a few tracks are missing from it. NetEase answers with the same kind
        // of timed LRC, and Kugou answers when NetEase misses too, so the
        // stage still has words to follow. A service that answered once was
        // reachable, so only total silence is "unreachable".
        let netEaseResult = await netEase(track: track, session: netEaseSession)
        if case .found(let lines) = netEaseResult {
            return .found(lines, .netEase)
        }
        let kugouResult = await kugou(track: track, session: kugouSession)
        return resolve(netEase: netEaseResult, kugou: kugouResult, lrclibFailed: !answered)
    }

    /// The answer when LRCLIB did not have the lyrics: NetEase's words, then
    /// Kugou's, or the truth about which services were actually unreachable.
    nonisolated static func resolve(
        netEase: FallbackResult,
        kugou: FallbackResult,
        lrclibFailed: Bool
    ) -> FetchResult {
        if case .found(let lines) = netEase { return .found(lines, .netEase) }
        if case .found(let lines) = kugou { return .found(lines, .kugou) }
        // LRCLIB may be the blocked one, but a fallback that answered without
        // lyrics means "no lyrics" is the truth here.
        let answered = netEase.answered || kugou.answered
        return !lrclibFailed || answered ? .notFound : .unreachable
    }

    /// The second source: search NetEase for the track, take the closest
    /// version and read its lyrics.
    private nonisolated static func netEase(track: Track, session: URLSession?) async -> FallbackResult {
        guard let search = NetEase.searchURL(title: track.title, artist: track.artist),
              let searchData = await NetEase.get(search, session: session) else { return .unreachable }
        let songs = NetEase.songs(from: searchData)
        guard let song = NetEase.best(
            of: songs,
            title: track.title,
            artist: track.artist,
            duration: track.duration
        ),
            let lyricURL = NetEase.lyricURL(id: song.id) else { return .none }
        guard let lyricData = await NetEase.get(lyricURL, session: session) else { return .unreachable }
        guard let lrc = NetEase.lyric(from: lyricData),
              let lines = NetEase.lines(fromLRC: lrc, duration: track.duration) else { return .none }
        return .found(lines)
    }

    /// The last source: search Kugou for the track, take the closest version,
    /// ask for its lyric candidates and read the words from the download.
    private nonisolated static func kugou(track: Track, session: URLSession?) async -> FallbackResult {
        guard let search = Kugou.searchURL(title: track.title, artist: track.artist),
              let searchData = await Kugou.get(search, session: session) else { return .unreachable }
        let songs = Kugou.songs(from: searchData)
        guard let song = Kugou.best(
            of: songs,
            title: track.title,
            artist: track.artist,
            duration: track.duration
        ) else { return .none }
        guard let lyricSearch = Kugou.lyricSearchURL(hash: song.hash, duration: track.duration),
              let candidateData = await Kugou.get(lyricSearch, session: session) else { return .unreachable }
        guard let candidate = Kugou.candidate(from: candidateData),
              let download = Kugou.downloadURL(id: candidate.id, accessKey: candidate.accessKey) else {
            return .none
        }
        guard let downloadData = await Kugou.get(download, session: session) else { return .unreachable }
        guard let lrc = Kugou.lyric(from: downloadData),
              let lines = LyricsCatalog.lines(fromLRC: lrc, duration: track.duration) else { return .none }
        return .found(lines)
    }
}