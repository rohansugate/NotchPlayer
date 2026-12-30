import AppKit
import Foundation

// MARK: - Stand-ins for the network

/// Fails every request: a network that resets connections outright.
final class BlockedProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
    }

    override func stopLoading() {}
}

/// Fails only LRCLIB: the filter that blocks it but lets NetEase through.
final class LRCLIBBlockedProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host?.hasSuffix("lrclib.net") == true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
    }

    override func stopLoading() {}
}

/// Answers 404: reachable, but nothing at that address.
final class NotFoundProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data())
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// Answers an empty NetEase search: the service has no entry for the track.
final class EmptySearchProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"result":{"songs":[]}}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// Answers an empty Kugou search: the service has no entry for the track.
final class EmptyKugouSearchProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"data":{"info":[]}}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// Answers 200 with a body: a reachable service with an answer.
final class AnsweredProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("{}".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// 404 for the timed lookup, a synced answer for the plain search.
final class SearchOnlyProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host?.hasSuffix("lrclib.net") == true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        let status = url.path.contains("/api/search") ? 200 : 404
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if status == 200 {
            client?.urlProtocol(self, didLoad: Data(#"[{"syncedLyrics":"[00:01.00]one\n[00:02.00]two"}]"#.utf8))
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// The plain search answers with a live cut first: the words have to come
/// from the hit whose running time is the track's.
final class VersionsProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host?.hasSuffix("lrclib.net") == true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        let status = url.path.contains("/api/search") ? 200 : 404
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if status == 200 {
            let body = #"[{"syncedLyrics":"[00:01.00]live words\n[00:02.00]live again","duration":240},"#
                + #"{"syncedLyrics":"[00:01.00]studio words\n[00:02.00]studio again","duration":181}]"#
            client?.urlProtocol(self, didLoad: Data(body.utf8))
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// 200 with no lyrics for the timed lookup: LRCLIB answered and has nothing.
final class EmptyGetProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host?.hasSuffix("lrclib.net") == true
            && request.url?.path.contains("/api/get") == true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("{}".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// The plain search never reaches LRCLIB.
final class BlockedSearchProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host?.hasSuffix("lrclib.net") == true
            && request.url?.path.contains("/api/search") == true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
    }

    override func stopLoading() {}
}

/// A session whose requests go through `protocols`, not the real network.
func session(_ protocols: [AnyClass]) -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = protocols
    return URLSession(configuration: configuration)
}

// MARK: - Checks

var failures: [String] = []

func expect(_ name: String, _ condition: Bool, _ detail: String = "") {
    if condition {
        print("ok   \(name)")
    } else {
        failures.append(name)
        print("FAIL \(name) \(detail)")
    }
}

MainActor.assumeIsolated {
    let track = Track(
        source: .spotify,
        title: "Sucker",
        artist: "Jonas Brothers",
        album: "Happiness Begins",
        duration: 181,
        position: 0,
        isPlaying: true,
        artwork: nil,
        filePath: nil
    )
    let lrclib = URL(string: "https://lrclib.net/api/get?artist_name=Jonas%20Brothers&track_name=Sucker&duration=181")!
    let blockedLRCLIB = session([LRCLIBBlockedProtocol.self])
    var done = false

    Task { @MainActor in
        // The one GET helper tells the three network answers apart.
        if case .transport = await LyricsHTTP.get(lrclib, timeout: 5, session: session([BlockedProtocol.self])) {
            expect("helper reports a transport failure", true)
        } else {
            expect("helper reports a transport failure", false)
        }
        if case .refused = await LyricsHTTP.get(lrclib, timeout: 5, session: session([NotFoundProtocol.self])) {
            expect("helper reports a non-200 answer", true)
        } else {
            expect("helper reports a non-200 answer", false)
        }
        if case .data = await LyricsHTTP.get(lrclib, timeout: 5, session: session([AnsweredProtocol.self])) {
            expect("helper reads a 200 answer", true)
        } else {
            expect("helper reads a 200 answer", false)
        }

        // LRCLIB blocked, NetEase live: the composed fallback the user asked for.
        switch await LyricsService.fetch(track: track, session: blockedLRCLIB) {
        case .found(let lines, let source):
            expect("blocked LRCLIB falls back to NetEase", source == .netEase, "source \(source.rawValue)")
            expect(
                "the fallback brings timed lyrics",
                lines.count > 10 && lines.first.map { abs($0.start - 0.231) < 0.01 } ?? false,
                "\(lines.count) lines"
            )
        case .notFound:
            expect("blocked LRCLIB falls back to NetEase", false, "got notFound")
        case .unreachable:
            expect("blocked LRCLIB falls back to NetEase", false, "got unreachable")
        }

        // The timed lookup misses but the plain search has the synced lyrics.
        switch await LyricsService.fetch(track: track, session: session([SearchOnlyProtocol.self])) {
        case .found(let lines, let source):
            expect(
                "a search hit counts as LRCLIB lyrics",
                source == .online && lines.count == 2,
                "source \(source.rawValue) lines \(lines.count)"
            )
        case .notFound:
            expect("a search hit counts as LRCLIB lyrics", false, "got notFound")
        case .unreachable:
            expect("a search hit counts as LRCLIB lyrics", false, "got unreachable")
        }

        // The search answers with a live cut first: the words have to come
        // from the hit whose running time is the track's.
        switch await LyricsService.fetch(track: track, session: session([VersionsProtocol.self])) {
        case .found(let lines, _):
            expect(
                "the search takes the cut that fits",
                lines.first?.text == "studio words",
                "got \(lines.first?.text ?? "nil")"
            )
        case .notFound:
            expect("the search takes the cut that fits", false, "got notFound")
        case .unreachable:
            expect("the search takes the cut that fits", false, "got unreachable")
        }

        // LRCLIB blocked, NetEase answered with no lyrics, Kugou live: the
        // last fallback brings its own timed words.
        let noNetEase = session([EmptySearchProtocol.self])
        let noKugou = session([EmptyKugouSearchProtocol.self])
        switch await LyricsService.fetch(
            track: track,
            session: blockedLRCLIB,
            netEaseSession: noNetEase
        ) {
        case .found(let lines, let source):
            expect("empty NetEase falls back to Kugou", source == .kugou, "source \(source.rawValue)")
            expect(
                "the Kugou fallback brings timed lyrics",
                lines.count > 10 && lines.first.map { $0.start < 1 } ?? false,
                "\(lines.count) lines"
            )
        case .notFound:
            expect("empty NetEase falls back to Kugou", false, "got notFound")
        case .unreachable:
            expect("empty NetEase falls back to Kugou", false, "got unreachable")
        }

        // No fallback has the words: the lookup reports no lyrics.
        if case .notFound = await LyricsService.fetch(
            track: track,
            session: blockedLRCLIB,
            netEaseSession: noNetEase,
            kugouSession: noKugou
        ) {
            expect("no lyrics from either fallback reports no lyrics", true)
        } else {
            expect("no lyrics from either fallback reports no lyrics", false)
        }

        // One answered lookup means LRCLIB was reachable, so misses are no
        // lyrics, not "couldn't reach".
        let answeredLRCLIB = session([EmptyGetProtocol.self, BlockedSearchProtocol.self])
        if case .notFound = await LyricsService.fetch(
            track: track,
            session: answeredLRCLIB,
            netEaseSession: noNetEase,
            kugouSession: noKugou
        ) {
            expect("an answered LRCLIB still reports no lyrics", true)
        } else {
            expect("an answered LRCLIB still reports no lyrics", false)
        }

        // Every source down.
        let down = session([BlockedProtocol.self])
        if case .unreachable = await LyricsService.fetch(
            track: track,
            session: blockedLRCLIB,
            netEaseSession: down,
            kugouSession: down
        ) {
            expect("all sources down report unreachable", true)
        } else {
            expect("all sources down report unreachable", false)
        }

        done = true
    }
    while !done { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }

    if failures.isEmpty {
        print("lyrics fetch ok")
        exit(0)
    }
    print("lyrics fetch FAILED: \(failures.joined(separator: ", "))")
    exit(1)
}