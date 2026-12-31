import AppKit

/// The scripts join fields with `ASCII character 31` (U+001F), not U+0001.
let trackSeparator = "\u{1F}"

/// Where a track came from. The sample is the app's one preview track, which
/// needs no player at all; nothing names it by a string.
enum PlaybackSource: Hashable {
    case music
    case spotify
    case amazon
    case sample

    /// The player's name, for labels and for its AppleScript.
    var name: String {
        switch self {
        case .music: "Music"
        case .spotify: "Spotify"
        case .amazon: "Amazon Music"
        case .sample: "Sample"
        }
    }

    /// The real players, in the order the app checks them.
    static let players: [PlaybackSource] = [.music, .spotify, .amazon]

    /// The app's bundle identifier. The sample has no app.
    var bundleID: String {
        switch self {
        case .music: "com.apple.Music"
        case .spotify: "com.spotify.client"
        case .amazon: "com.amazon.music"
        case .sample: ""
        }
    }

    /// Music and Spotify take AppleScript commands. Amazon Music does not.
    var isControllable: Bool {
        self == .music || self == .spotify
    }
}

struct Track {
    var source: PlaybackSource
    var title: String
    var artist: String
    var album: String
    var duration: Double
    var position: Double
    var isPlaying: Bool
    var artwork: NSImage?
    /// Only Music can report where the file lives; Spotify streams.
    var filePath: String?

    var id: String { source.name + "\u{1}" + title + "\u{1}" + artist }
}

/// What one read produced: a track, nothing playing, or the Automation
/// permission answer macOS gave instead of a track.
enum ReadResult {
    case track(Track)
    case idle
    case denied
    case undecided
    /// The script did not answer at all before the watchdog killed it, which
    /// in practice means macOS is waiting on a permission prompt.
    case silent
}

/// The Automation answer for one player, as the Setup page shows it: whether
/// macOS will let Notch Player read and control that app.
enum ControlAccess: Equatable {
    /// The player is not open, so no read can be made.
    case notRunning
    /// Open, but not read yet since this launch.
    case notChecked
    /// A read is waiting, which in practice means macOS has a prompt up.
    case waiting
    case allowed
    case needsPermission
}

/// Every AppleScript the app runs lives here so the selftest can compile each
/// one. `st` is a reserved token in AppleScript — that is why the state text
/// variable is called `stateText` everywhere.
enum AppleScripts {
    static let musicRead = """
    tell application "Music"
        try
            if player state is stopped then return ""
            set t to current track
            set stateText to (player state as text)
            set filePath to ""
            try
                set filePath to POSIX path of (location of t)
            end try
            return (name of t) & (ASCII character 31) & (artist of t) & (ASCII character 31) & (album of t) & (ASCII character 31) & (duration of t as text) & (ASCII character 31) & (player position as text) & (ASCII character 31) & stateText & (ASCII character 31) & filePath
        on error errMsg number errNum
            if errNum is -1743 then return "!denied"
            if errNum is -1744 then return "!undecided"
            return ""
        end try
    end tell
    """

    static let spotifyRead = """
    tell application "Spotify"
        try
            if player state is stopped then return ""
            set t to current track
            set stateText to (player state as text)
            return (name of t) & (ASCII character 31) & (artist of t) & (ASCII character 31) & (album of t) & (ASCII character 31) & ((duration of t) / 1000 as text) & (ASCII character 31) & (player position as text) & (ASCII character 31) & stateText
        on error errMsg number errNum
            if errNum is -1743 then return "!denied"
            if errNum is -1744 then return "!undecided"
            return ""
        end try
    end tell
    """

    /// Amazon Music has no AppleScript dictionary. Its track comes from the
    /// system Now Playing state, read through the local MediaRemote framework,
    /// and only when the owner is Amazon Music. The reply uses the same field
    /// layout as the AppleScript reads, so one parser handles all three.
    static let amazonRead = """
    ObjC.import('Foundation');
    (function () {
        function text(value) {
            try { var s = ObjC.unwrap(value); return s == null ? '' : String(s); } catch (e) { return ''; }
        }
        function number(value) {
            var n = Number(text(value));
            return isFinite(n) ? n : 0;
        }
        try {
            var bundle = $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/');
            if (!bundle || !bundle.load) return '';
            var request = $.NSClassFromString('MRNowPlayingRequest');
            if (!request) return '';
            var path = request.localNowPlayingPlayerPath;
            var client = path ? path.client : null;
            if (!client || text(client.bundleIdentifier) !== 'com.amazon.music') return '';
            var item = request.localNowPlayingItem;
            if (!item) return '';
            var info = item.nowPlayingInfo;
            var meta = item.metadata;
            var rate = number(meta && meta.playbackRate);
            return [
                info ? text(info.valueForKey('kMRMediaRemoteNowPlayingInfoTitle')) : '',
                info ? text(info.valueForKey('kMRMediaRemoteNowPlayingInfoArtist')) : '',
                info ? text(info.valueForKey('kMRMediaRemoteNowPlayingInfoAlbum')) : '',
                String(number(meta && meta.duration)),
                String(number(meta && meta.calculatedPlaybackPosition)),
                rate > 0 ? 'playing' : 'paused'
            ].join(String.fromCharCode(31));
        } catch (e) {
            return '';
        }
    })();
    """

    /// A read returns this instead of a track when macOS will not let the app
    /// control that player without consent: -1743 denied, -1744 undecided.
    static let consentDenied = "!denied"
    static let consentUndecided = "!undecided"

    static func musicArtwork(to path: String) -> String {
        """
        tell application "Music"
            try
                set d to (data of artwork 1 of current track)
                set f to open for access (POSIX file "\(path)") with write permission
                set eof f to 0
                write d to f
                close access f
                return "ok"
            on error
                return "none"
            end try
        end tell
        """
    }

    static let spotifyArtworkURL = """
    tell application "Spotify"
        try
            return artwork url of current track
        on error
            return ""
        end try
    end tell
    """

    static func command(_ verb: String, app: String) -> String {
        "tell application \"\(app)\" to \(verb)"
    }

    static var all: [String] {
        [
            musicRead,
            spotifyRead,
            musicArtwork(to: NSTemporaryDirectory() + "notchplayer-scriptcheck.jpg"),
            spotifyArtworkURL,
            command("playpause", app: "Music"),
            command("next track", app: "Spotify"),
            command("previous track", app: "Music")
        ]
    }
}

/// Runs one AppleScript with a watchdog: osascript can sit inside a consent
/// prompt forever, and that must never hold up a poll.
enum ScriptRunner {
    /// How the script ended: with output, with nothing to say, or not at all
    /// (it could not run, it failed, or the watchdog killed it).
    enum Output: Equatable {
        case text(String)
        case empty
        case silent
    }

    /// Runs osascript off the main actor with a 4 second limit, then a kill it
    /// cannot ignore, so a stuck prompt can never freeze the polling loop.
    /// The read scripts report a denied or undecided consent as a marker, so
    /// an empty answer still only means "nothing is playing".
    nonisolated static func run(
        _ source: String,
        language: String = "AppleScript"
    ) async -> Output {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                process.arguments = ["-l", language, "-e", source]

                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = FileHandle.nullDevice

                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: .silent)
                    return
                }

                // SIGTERM first, so a well-behaved script can clean up,
                // then SIGKILL, which even a prompt-blocked one honours.
                DispatchQueue.global().asyncAfter(deadline: .now() + 4) {
                    if process.isRunning { process.terminate() }
                }
                DispatchQueue.global().asyncAfter(deadline: .now() + 5) {
                    if process.isRunning {
                        kill(process.processIdentifier, SIGKILL)
                    }
                }

                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()

                guard process.terminationStatus == 0,
                      let text = String(data: data, encoding: .utf8)?
                          .trimmingCharacters(in: .whitespacesAndNewlines) else {
                    continuation.resume(returning: .silent)
                    return
                }
                continuation.resume(returning: text.isEmpty ? .empty : .text(text))
            }
        }
    }
}

/// The sample preview: one reference song, looked up in the same iTunes
/// Search API a live track's cover comes from, so its title, artist, album,
/// duration and artwork are real rather than written down here. It owns its
/// own clock, so nothing outside this type needs to know the sample is up.
struct SampleRun {
    /// The one reference song the preview shows.
    static let reference = "FEVER DREAM Alex Warren"

    /// The sample against no network at all: the preview's own title and its
    /// own lines, so the demo still shows when the lookup cannot answer.
    static let local = SampleRun(
        track: Track(
            source: .sample,
            title: "Demo",
            artist: "Notch Player",
            album: "Preview",
            duration: DemoLyrics.duration,
            position: 0,
            isPlaying: true,
            artwork: nil,
            filePath: nil
        ),
        coverURL: nil,
        isLocal: true
    )

    private(set) var track: Track
    let coverURL: URL?
    /// Whether this is the stand-in with no lookup behind it, which the real
    /// reference song may still replace.
    let isLocal: Bool
    private var start = Date()
    private var offset: Double = 0
    private var aligned = false

    /// The real-song position the preview is showing at any instant.
    func position(at date: Date) -> Double {
        min(track.duration, offset + date.timeIntervalSince(start))
    }

    /// Opens the preview on its first synced line rather than on the prelude.
    /// Only the first call has any effect.
    mutating func align(to position: Double) {
        guard !aligned else { return }
        aligned = true
        offset = position
        start = Date()
    }

    mutating func setArtwork(_ image: NSImage) {
        track.artwork = image
    }

    /// Looks the reference song up once, with a short timeout so a slow
    /// network cannot stall the preview.
    static func load() async -> SampleRun? {
        var components = URLComponents(string: "https://itunes.apple.com/search")
        components?.queryItems = [
            URLQueryItem(name: "term", value: reference),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "1")
        ]
        guard let url = components?.url else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 10

        struct Payload: Decodable {
            struct Song: Decodable {
                let trackName: String
                let artistName: String
                let collectionName: String
                let trackTimeMillis: Double
                let artworkUrl100: String
            }
            let results: [Song]
        }
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              let song = payload.results.first else { return nil }

        let track = Track(
            source: .sample,
            title: song.trackName,
            artist: song.artistName,
            album: song.collectionName,
            duration: song.trackTimeMillis / 1000,
            position: 0,
            isPlaying: true,
            artwork: nil,
            filePath: nil
        )
        let cover = URL(
            string: song.artworkUrl100.replacingOccurrences(of: "100x100bb", with: "600x600bb")
        )
        return SampleRun(track: track, coverURL: cover, isLocal: false)
    }
}

/// The lyric clock. A player is read once a poll and the read takes time, so
/// the position it reports is the one the player had when it answered, not at
/// the end of the poll. The clock is anchored at that instant and runs on the
/// wall clock between reads, so a slow read never pulls the words back by the
/// length of the read; it is taken again as soon as the player has really
/// moved — a seek, a pause or a resume — or the reading differs by more than
/// the read's own noise.
struct Playhead {
    /// A reading this close to the running clock is the read's own noise.
    static let quiet = 0.05

    private var anchor: Double = 0
    private var date = Date()
    private var playing = false
    private var duration: Double = 0

    /// The position at an instant between reads.
    func position(at instant: Date = Date()) -> Double {
        guard playing else { return anchor }
        let running = anchor + instant.timeIntervalSince(date)
        let limit = duration > 0 ? duration : running
        return min(max(running, 0), max(limit, 0))
    }

    /// Starts a new track on the reading that came with it.
    mutating func start(at reading: Double, duration: Double, playing: Bool, at instant: Date) {
        anchor = reading
        date = instant
        self.playing = playing
        self.duration = duration
    }

    /// One reading, `instant` being when the player answered it. A paused
    /// player stops the clock on the paused position, so a resume starts
    /// where the player is rather than where the clock had run to.
    mutating func read(_ reading: Double, playing: Bool, at instant: Date, duration: Double) {
        self.duration = duration
        guard playing else {
            anchor = reading
            date = instant
            self.playing = false
            return
        }

        let running = position(at: instant)
        let wasPlaying = self.playing
        self.playing = true
        guard !wasPlaying || abs(reading - running) > Self.quiet else {
            // The clock is already on the player: keep running, so a reading
            // a few milliseconds late never makes the words stutter.
            return
        }

        anchor = reading
        date = instant
    }
}

@MainActor
final class NowPlayingService: ObservableObject {
    @Published private(set) var track: Track?
    /// When the chosen player answered its last read, for `--sync`: the clock
    /// is anchored on that reading, so its age and its position can be named
    /// without asking a second time.
    private(set) var musicReadAt: Date?
    /// Non-nil when a running player would not answer, which in practice means
    /// the Automation permission is denied or still waiting to be granted.
    @Published private(set) var hint: String?
    /// What macOS last answered for each player's control access. Only a real
    /// read result writes these, so a muted retry never erases the answer.
    @Published private(set) var controls: [PlaybackSource: ControlAccess] = [:]

    /// What macOS last answered for one player's control access.
    func control(for source: PlaybackSource) -> ControlAccess {
        controls[source] ?? .notRunning
    }

    private func setControl(_ value: ControlAccess, for source: PlaybackSource) {
        guard controls[source] != value else { return }
        controls[source] = value
    }

    private var loop: Task<Void, Never>?
    private var clock = Playhead()
    private var loadedArtworkFor = ""
    private var lastArtworkAttempt = Date.distantPast
    private var intervalNanos: UInt64 = 1_000_000_000
    /// The sample preview while it is up; it owns its clock, so its position
    /// advances without asking any player.
    private var sample: SampleRun?
    var isDemo: Bool { sample != nil }
    /// Players whose read did not answer, either because macOS is waiting on
    /// a consent prompt or because the player was slow to start; left alone
    /// until this moment.
    private var muted: [String: Date] = [:]

    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.poll()
                let interval = self?.intervalNanos ?? 1_000_000_000
                try? await Task.sleep(nanoseconds: interval)
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
    }

    /// Shows the sample: real metadata and cover from the iTunes search the
    /// app already uses for artwork, with no player asked anything. The clock
    /// starts at zero; `alignDemo` moves it onto the first synced line.
    func beginDemo() async {
        // A real player may answer during the lookup; never cover it, and never
        // cover a real track. The local stand-in may still be replaced.
        guard track == nil || sample?.isLocal == true,
              let run = await SampleRun.load() else { return }
        // A real player may also answer while the lookup is out.
        guard track == nil || sample?.isLocal == true else { return }
        sample = run
        loadedArtworkFor = run.track.id
        track = run.track

        guard let url = run.coverURL, let image = await Self.downloadImage(url) else { return }
        guard var current = sample, current.track.id == run.track.id,
              track?.source == .sample else { return }
        current.setArtwork(image)
        sample = current
        track = current.track
    }

    /// Shows the local sample at once, without any lookup: `--demo` uses it so
    /// the stage appears on the first frame, and the selftest uses it to bring
    /// a stage up that can really be moved.
    func seedSample() {
        guard sample == nil, track == nil else { return }
        sample = .local
        track = SampleRun.local.track
    }

    /// Opens the sample on its first synced line rather than on the prelude.
    func alignDemo(to position: Double) {
        guard var run = sample else { return }
        run.align(to: position)
        sample = run
    }

    /// Ends the sample for good: stop its clock, clear the sample track and
    /// let the island collapse, so a finished preview leaves nothing behind.
    func endDemo() {
        guard sample != nil else { return }
        sample = nil
        track = nil
        loadedArtworkFor = ""
    }

    /// Position at any instant between polls, so the lyrics and the progress
    /// bar follow what is playing rather than the last read.
    func position(at date: Date = Date()) -> Double {
        guard track != nil else { return 0 }
        if let sample {
            return sample.position(at: date)
        }
        return clock.position(at: date)
    }

    // MARK: - Transport

    func togglePlayPause() { send("playpause", settle: 250_000_000) }
    func next() { send("next track", settle: 450_000_000) }
    func previous() { send("previous track", settle: 450_000_000) }

    private func send(_ verb: String, settle: UInt64) {
        // The sample has no player to command, and Amazon Music takes no
        // AppleScript commands.
        guard !isDemo, let source = track?.source, source.isControllable else { return }
        let script = AppleScripts.command(verb, app: source.name)
        Task.detached { _ = await ScriptRunner.run(script) }
        Task {
            try? await Task.sleep(nanoseconds: settle)
            await poll()
        }
    }

    // MARK: - Polling

    private func poll() async {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))

        // The Setup page follows the player itself, not one poll: a player
        // that quits is shown as not open, and one that opens is read on this
        // poll and then answered by the result below.
        for source in PlaybackSource.players {
            if running.contains(source.bundleID) {
                if control(for: source) == .notRunning { setControl(.notChecked, for: source) }
            } else if control(for: source) != .notRunning {
                setControl(.notRunning, for: source)
            }
        }

        // A read doubles as the Automation check: it returns a track when macOS
        // allows it, fails fast when it is denied, and waits on the system
        // prompt while it is still undecided. A player that does not answer by
        // the watchdog's deadline is left alone for a while, so a prompt waiting
        // for an answer is never asked again on every poll.
        let now = Date()
        var quiet: [(name: String, needsConsent: Bool)] = []
        var silentPlayers: Set<String> = []

        func ready(_ name: String) -> Bool {
            (muted[name] ?? .distantPast) <= now
        }

        // While something is playing, only that app is read. Paused or idle, all
        // are checked, at a slower rate. A sample track must not narrow this, or
        // the real players would never get a look in.
        func wantsRead(_ source: PlaybackSource) -> Bool {
            guard running.contains(source.bundleID), ready(source.name) else { return false }
            if let current = track, current.isPlaying, current.source != .sample {
                return current.source == source
            }
            return true
        }

        // One player at a time, so a fresh build shows one prompt at a time:
        // while one is waiting on macOS, the rest wait for the next poll.
        // Spotify comes first, then Music, then Amazon Music. Amazon Music has
        // no AppleScript, so its read is a JavaScript for Automation script.
        let readOrder: [(source: PlaybackSource, script: String, language: String)] = [
            (.spotify, AppleScripts.spotifyRead, "AppleScript"),
            (.music, AppleScripts.musicRead, "AppleScript"),
            (.amazon, AppleScripts.amazonRead, "JavaScript")
        ]
        var candidates: [Track] = []
        // When each player answered its read: the clock is anchored there,
        // not at the end of the poll, so one slow read cannot pull another
        // app's words back by the length of that read.
        var readAt: [PlaybackSource: Date] = [:]
        for entry in readOrder {
            guard quiet.isEmpty, wantsRead(entry.source) else { continue }
            let (result, at) = await Self.read(
                entry.script,
                from: entry.source,
                language: entry.language
            )
            readAt[entry.source] = at
            switch result {
            case .track(let found):
                candidates.append(found)
                musicReadAt = at
                setControl(.allowed, for: entry.source)
            case .denied, .undecided:
                quiet.append((entry.source.name, true))
                setControl(.needsPermission, for: entry.source)
            case .silent:
                silentPlayers.insert(entry.source.name)
                quiet.append((entry.source.name, false))
                setControl(.waiting, for: entry.source)
            case .idle:
                // An idle read still proves the consent: the app answered.
                setControl(.allowed, for: entry.source)
            }
        }

        // A denied consent is retried every fifteen seconds so a grant in
        // System Settings is noticed quickly; a read that did not answer at all
        // (a slow launch, or a prompt nobody has answered) is retried every
        // ten seconds and is not blamed on the permission.
        for entry in quiet {
            muted[entry.name] = now.addingTimeInterval(entry.needsConsent ? 15 : 10)
        }
        // The published control state is the one owner of the hint: only a
        // denied or undecided read blames the permission, and a player that
        // is closed is already reported as not running.
        var needsConsent: [String] = []
        if control(for: .spotify) == .needsPermission {
            needsConsent.append("Spotify")
        }
        if control(for: .music) == .needsPermission {
            needsConsent.append("Music")
        }
        let nextHint = needsConsent.isEmpty
            ? nil
            : "Allow Notch Player to control \(needsConsent.joined(separator: " and ")) in System Settings → Privacy & Security → Automation."
        // `@Published` notifies on every write, so only rewrite the hint when
        // it actually changes.
        if hint != nextHint {
            hint = nextHint
        }

        let chosen = candidates.first(where: { $0.isPlaying }) ?? candidates.first

        // A new track starts the clock on its reading; a reading for the
        // track already playing is taken at the instant the player answered.
        if let chosen {
            let sampledAt = readAt[chosen.source] ?? now
            if chosen.id == track?.id {
                clock.read(
                    chosen.position,
                    playing: chosen.isPlaying,
                    at: sampledAt,
                    duration: chosen.duration
                )
            } else {
                clock.start(
                    at: chosen.position,
                    duration: chosen.duration,
                    playing: chosen.isPlaying,
                    at: sampledAt
                )
            }
        }

        // A real player always wins: drop the sample the moment one answers.
        if chosen != nil, isDemo {
            sample = nil
        }

        // The sample does not need a fast feed; a real player does.
        intervalNanos = isDemo
            ? 20_000_000_000
            : (chosen?.isPlaying == true ? 1_000_000_000 : 3_000_000_000)

        guard var next = chosen else {
            // A player that did not answer — a slow launch, or a prompt nobody
            // has answered — keeps the last track up while its own player is
            // still running, rather than blanking the island until the next
            // read.
            if !isDemo, let current = track,
               silentPlayers.contains(current.source.name),
               running.contains(current.source.bundleID) {
                intervalNanos = 3_000_000_000
                return
            }
            // The sample track stays up until a real player answers.
            if isDemo { return }
            track = nil
            loadedArtworkFor = ""
            return
        }

        if next.id == loadedArtworkFor {
            next.artwork = track?.artwork
        } else if Date().timeIntervalSince(lastArtworkAttempt) > 8 {
            lastArtworkAttempt = Date()
            if let artwork = await Self.loadArtwork(for: next) {
                loadedArtworkFor = next.id
                next.artwork = artwork
            }
        }

        track = next
    }

    /// Reads one player through its script, so both share one path. Answers
    /// with when the player answered too: its position belongs to that
    /// instant, and the script reads it as its last step.
    private nonisolated static func read(
        _ script: String,
        from source: PlaybackSource,
        language: String = "AppleScript"
    ) async -> (result: ReadResult, sampledAt: Date) {
        let output = await ScriptRunner.run(script, language: language)
        let sampledAt = Date()
        let result: ReadResult
        switch output {
        case .text(let out):
            result = readResult(from: out, source: source)
        case .empty:
            result = .idle
        case .silent:
            result = .silent
        }
        return (result, sampledAt)
    }

    /// Maps a script reply to a read result. Internal so the selftest can
    /// assert the consent markers without running osascript.
    nonisolated static func readResult(from out: String, source: PlaybackSource) -> ReadResult {
        if out == AppleScripts.consentDenied { return .denied }
        if out == AppleScripts.consentUndecided { return .undecided }
        return parse(out, source: source).map(ReadResult.track) ?? .idle
    }

    /// Internal so the selftest can assert the wire format without needing TCC.
    nonisolated static func parse(_ raw: String, source: PlaybackSource) -> Track? {
        let fields = raw.components(separatedBy: trackSeparator)
        guard fields.count >= 6 else { return nil }
        let duration = Double(fields[3]) ?? 0
        let position = Double(fields[4]) ?? 0
        let path = fields.count >= 7
            ? fields[6].trimmingCharacters(in: .whitespacesAndNewlines)
            : ""
        return Track(
            source: source,
            title: fields[0],
            artist: fields[1],
            album: fields[2],
            duration: duration.isFinite ? duration : 0,
            position: position.isFinite ? position : 0,
            isPlaying: fields[5].lowercased().contains("playing"),
            artwork: nil,
            filePath: path.isEmpty ? nil : path
        )
    }

    private nonisolated static func loadArtwork(for track: Track) async -> NSImage? {
        if track.source == .music {
            let path = NSTemporaryDirectory() + "notchplayer-art-music.jpg"
            _ = await ScriptRunner.run(AppleScripts.musicArtwork(to: path))
            if let image = NSImage(contentsOfFile: path), image.size.width > 1 {
                return image
            }
            return nil
        }

        if track.source == .spotify {
            guard case .text(let raw) = await ScriptRunner.run(AppleScripts.spotifyArtworkURL),
                  let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
                  url.scheme == "https" else { return nil }
            return await downloadImage(url)
        }

        // Amazon Music gives no artwork URL through Now Playing, so the cover
        // comes from the same iTunes Search lookup the sample track uses.
        if track.source == .amazon {
            return await itunesArtwork(title: track.title, artist: track.artist)
        }

        return nil
    }

    private nonisolated static func itunesArtwork(title: String, artist: String) async -> NSImage? {
        var components = URLComponents(string: "https://itunes.apple.com/search")
        components?.queryItems = [
            URLQueryItem(name: "term", value: "\(title) \(artist)"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "1")
        ]
        guard let url = components?.url else { return nil }

        struct Payload: Decodable {
            struct Song: Decodable { let artworkUrl100: String }
            let results: [Song]
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              let art = payload.results.first?.artworkUrl100,
              let imageURL = URL(string: art.replacingOccurrences(of: "100x100bb", with: "600x600bb")) else {
            return nil
        }
        return await downloadImage(imageURL)
    }

    private nonisolated static func downloadImage(_ url: URL) async -> NSImage? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        guard let (data, _) = try? await URLSession.shared.data(for: request) else { return nil }
        return NSImage(data: data)
    }

}
