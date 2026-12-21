import Foundation

/// `--sync`'s readout: one line a second naming the clock the words follow,
/// Music's own position from the app's own poll, the drift between them, where
/// the words came from and the line being centred (with the sung word), so one
/// run tells a line-level drift from a within-line one.
@MainActor
final class SyncReadout {
    private let player: NowPlayingService
    private let lyrics: LyricsService
    private let settings: AppSettings
    private var shown: String?

    init(player: NowPlayingService, lyrics: LyricsService, settings: AppSettings) {
        self.player = player
        self.lyrics = lyrics
        self.settings = settings
    }

    func start() {
        Task { [weak self] in
            // The first poll takes a moment: the header should open the log
            // rather than follow the first line.
            for _ in 0..<30 where self?.player.track == nil {
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            while !Task.isCancelled {
                guard let self else { return }
                let started = Date()
                self.emit()
                let spent = Date().timeIntervalSince(started)
                try? await Task.sleep(
                    nanoseconds: UInt64(max(1 - spent, 0.2) * 1_000_000_000)
                )
            }
        }
    }

    private func emit() {
        if let track = player.track, track.title != shown {
            shown = track.title
            write("track \(track.title) — \(track.artist)\n")
        }
        // A paused or idle player has no drift to show, so the run names
        // that and keeps polling: started before play, it begins measuring
        // the moment a song starts.
        guard player.track?.isPlaying == true else {
            write(Self.waiting(player.track) + "\n")
            return
        }
        let clock = player.position()
        let (music, drift) = musicColumn(clock: clock)
        // The line named here is the one the stage shows, so it is read at
        // the listener's offset rather than the player's raw clock.
        let frame = LyricTiming.frame(
            at: LyricTiming.shifted(clock, by: settings.lyricOffset),
            lines: lyrics.lines
        )
        let source = lyrics.source?.rawValue ?? (lyrics.missing ? "none" : "looking")
        let line = Self.syncLine(
            clock: clock,
            music: music,
            drift: drift,
            source: source,
            frame: frame,
            lines: lyrics.lines,
            duration: player.track?.duration ?? 0,
            offset: settings.lyricOffset
        )
        write(line + "\n")
    }

    private func write(_ text: String) {
        FileHandle.standardOutput.write(Data(text.utf8))
    }

    /// Music's own column: the last reading the app's poll took, its source,
    /// its state and how long ago it answered, so no second read is asked and
    /// a frozen clock still names itself.
    private func musicColumn(clock: Double) -> (music: String, drift: String) {
        guard let track = player.track, track.source != .sample,
              let readAt = player.musicReadAt else {
            return ("idle", "—")
        }
        return Self.musicLine(
            source: track.source.name,
            position: track.position,
            playing: track.isPlaying,
            age: Date().timeIntervalSince(readAt),
            clock: clock
        )
    }

    /// The line a paused or idle run prints instead of measuring: it names
    /// the state and keeps polling, so a run started before play still
    /// measures the drift once the song starts.
    nonisolated static func waiting(_ track: Track?) -> String {
        guard let track else { return "waiting for a song…  nothing playing" }
        return "waiting for a song…  \(track.title) — \(track.artist) is paused"
    }

    /// The Music column and the drift, from one reading and the clock.
    nonisolated static func musicLine(
        source: String,
        position: Double,
        playing: Bool,
        age: Double,
        clock: Double
    ) -> (music: String, drift: String) {
        let music = String(
            format: "%@ %.2fs %@ %.1fs ago",
            source,
            position,
            playing ? "playing" : "paused",
            age
        )
        guard playing else { return (music, "—") }
        return (music, String(format: "%+.2fs", clock - (position + age)))
    }

    /// One `--sync` line: the clock, Music's own position, the drift between
    /// them, the words' source, the line the sheet centres (with the word
    /// being sung), the track's length and where the words end, so a run tells
    /// a line-level drift from a within-line one — even while paused.
    nonisolated static func syncLine(
        clock: Double,
        music: String,
        drift: String,
        source: String,
        frame: LyricFrame,
        lines: [LyricLine],
        duration: Double,
        offset: Double = 0
    ) -> String {
        let seconds = String(format: "%.2f", clock)
        let line: String
        if let current = frame.line, lines.indices.contains(frame.index) {
            let end = LyricTiming.end(of: frame.index, lines: lines)
            line = "line \(frame.index + 1)/\(lines.count) "
                + String(format: "%.2f..%.2f", current.start, end)
                + " \"\(current.text)\""
        } else {
            line = lines.isEmpty
                ? (source == "looking" ? "line — (looking)" : "line — (no lyrics)")
                : "line — (before the first line)"
        }
        let word = frame.words.indices.contains(frame.activeWord)
            ? "word \(frame.activeWord + 1)/\(frame.words.count) \"\(frame.words[frame.activeWord])\""
            : "word —"
        // The track's length and the words' last stamp are what tell a set of
        // another cut even while the player is paused: a shorter cut's words
        // end well before the end and run fast over this track.
        let ends = lines.last.map {
            String(format: "  track %.1fs  set ends %.2fs", duration, $0.start)
        } ?? ""
        // The correction is named too: the run that lines up a late stream
        // must show the nudge doing the work, not a raw clock beside a
        // shifted line.
        let shift = offset == 0 ? "" : String(format: "  offset %+.1fs", offset)
        return "sync  clock \(seconds)s\(shift)  music \(music)  drift \(drift)  source \(source)  \(line)  \(word)\(ends)"
    }
}
