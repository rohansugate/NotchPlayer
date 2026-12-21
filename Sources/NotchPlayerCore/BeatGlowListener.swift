import AppKit
import Combine
import CoreAudio
import Foundation

/// The audio side of Beat Glow. It taps Music and Spotify with an unmuted
/// process tap, so the players keep their own sound and the app only reads its
/// loudness. The tap is not connected to the output device: nothing is
/// filtered, recorded or played twice.
@MainActor
final class BeatListener {
    enum Status: Equatable {
        case off
        case waiting
        case starting
        case running(String)
        case noAudioPermission
        case failed(String)
    }

    var onStatus: ((Status) -> Void)?

    private(set) var status: Status = .off {
        didSet {
            guard status != oldValue else { return }
            onStatus?(status)
        }
    }

    private let signal: BeatSignal
    private let player: NowPlayingService
    private var tappedNames = ""
    private var activated = false
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var ioProcID: AudioDeviceIOProcID?
    /// The processes the live tap covers. A player that opens or quits changes
    /// this set, and the tap is rebuilt rather than left on a missing app.
    private var listeningProcesses: [AudioObjectID] = []
    private var aliveTimer: Timer?
    private var monitorTimer: Timer?
    private var reconcileTimer: Timer?
    private var silentSeconds: Double = 0

    init(signal: BeatSignal, player: NowPlayingService) {
        self.signal = signal
        self.player = player

        // A player that opens or starts after the tap was set up must not make
        // the listener wait for the user to visit the page.
        player.$track
            .map { "\($0?.source.name ?? "none"):\($0?.isPlaying == true)" }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.activated else { return }
                self.begin()
            }
            .store(in: &cancellables)
    }

    private var cancellables: Set<AnyCancellable> = []

    /// Called when Beat Glow is switched on. Nothing happens before this.
    func start() {
        guard !activated else { return }
        activated = true
        status = .starting
        begin()
        reconcileTimer?.invalidate()
        reconcileTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.activated else { return }
                self.begin()
            }
        }
    }

    /// A deliberate retry after a denied permission or a device failure. The
    /// old tap is torn down first, so granting the permission and pressing
    /// Try Again works without a relaunch.
    func retry() {
        guard activated else { return }
        teardown(status: .starting)
        begin()
    }

    func stop() {
        activated = false
        reconcileTimer?.invalidate()
        reconcileTimer = nil
        teardown(status: .off)
    }

    /// Starts a tap when there is a player to hear, and otherwise waits. A
    /// failed or denied tap stays put until the user asks again.
    private func begin() {
        guard activated else { return }
        switch status {
        case .noAudioPermission, .failed:
            return
        case .off, .waiting, .starting, .running:
            break
        }
        guard #available(macOS 14.2, *) else {
            status = .failed("Beat Glow needs macOS 14.2 or newer.")
            return
        }
        // A device that is still becoming ready must be left alone: the
        // reconcile timer would otherwise tear its tap down before the
        // three-second wait can finish.
        if status == .starting, aggregateID != AudioObjectID(kAudioObjectUnknown) {
            return
        }

        let players = runningPlayers()
        guard !players.isEmpty else {
            teardown(status: .waiting)
            return
        }
        let processes = players
            .compactMap { EqualizerAudio.processObject(for: $0.pid) }
            .sorted()
        guard !processes.isEmpty else {
            teardown(status: .waiting)
            return
        }
        if ioProcID != nil {
            // A second player joined, or one quit: a tap for the old set
            // would either miss the new player or wait on a dead one.
            guard processes != listeningProcesses else { return }
            teardown(status: .starting)
        }
        startTap(players)
    }

    private func runningPlayers() -> [(source: PlaybackSource, pid: pid_t)] {
        let sources: [(PlaybackSource, String)] = [
            (.music, "com.apple.Music"),
            (.spotify, "com.spotify.client")
        ]
        var players: [(source: PlaybackSource, pid: pid_t)] = []
        for (source, bundleID) in sources {
            guard let app = NSRunningApplication
                .runningApplications(withBundleIdentifier: bundleID)
                .first(where: { !$0.isTerminated }) else { continue }
            players.append((source, app.processIdentifier))
        }
        return players
    }

    @available(macOS 14.2, *)
    private func startTap(_ players: [(source: PlaybackSource, pid: pid_t)]) {
        let tapped = players.compactMap { player -> (PlaybackSource, AudioObjectID)? in
            guard let process = EqualizerAudio.processObject(for: player.pid) else {
                return nil
            }
            return (player.source, process)
        }
        guard !tapped.isEmpty else {
            teardown(status: .waiting)
            return
        }
        teardown(status: .starting)

        do {
            let description = CATapDescription(
                stereoMixdownOfProcesses: tapped.map(\.1)
            )
            let tapUUID = UUID()
            description.uuid = tapUUID
            description.isPrivate = true
            // An unmuted tap leaves the player's own audio alone: the app gets
            // a copy, and the aggregate below has no output to play it into.
            description.muteBehavior = .unmuted

            var createdTap = AudioObjectID(kAudioObjectUnknown)
            let tapStatus = AudioHardwareCreateProcessTap(description, &createdTap)
            guard tapStatus == noErr,
                  createdTap != AudioObjectID(kAudioObjectUnknown) else {
                throw EqualizerAudioError.tap(tapStatus)
            }
            tapID = createdTap

            // A tap-only aggregate: no subdevice, no output, so the real
            // device is never touched and two listeners cannot fight over it.
            let aggregate: [String: Any] = [
                kAudioAggregateDeviceNameKey: "Notch Player Beat Glow",
                kAudioAggregateDeviceUIDKey: "np-beat-glow-\(UUID().uuidString)",
                kAudioAggregateDeviceIsPrivateKey: true,
                kAudioAggregateDeviceIsStackedKey: false,
                kAudioAggregateDeviceTapAutoStartKey: true,
                kAudioAggregateDeviceTapListKey: [[
                    kAudioSubTapUIDKey: tapUUID.uuidString,
                    kAudioSubTapDriftCompensationKey: true
                ]]
            ]
            var createdAggregate = AudioObjectID(kAudioObjectUnknown)
            let aggregateStatus = AudioHardwareCreateAggregateDevice(
                aggregate as CFDictionary,
                &createdAggregate
            )
            guard aggregateStatus == noErr,
                  createdAggregate != AudioObjectID(kAudioObjectUnknown) else {
                throw EqualizerAudioError.aggregate(aggregateStatus)
            }
            aggregateID = createdAggregate
            listeningProcesses = tapped.map(\.1).sorted()
            tappedNames = tapped.map(\.0.name).joined(separator: " and ")

            if EqualizerAudio.isAlive(createdAggregate) {
                finishStart()
            } else {
                waitForAggregate()
            }
        } catch {
            teardown(status: .failed(error.localizedDescription))
        }
    }

    /// A new aggregate returns before it is ready, so the IOProc is connected
    /// only after the device answers. The main run loop stays free in between.
    @available(macOS 14.2, *)
    private func waitForAggregate() {
        aliveTimer?.invalidate()
        let deadline = Date().addingTimeInterval(3)
        aliveTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if EqualizerAudio.isAlive(self.aggregateID) {
                    self.aliveTimer?.invalidate()
                    self.aliveTimer = nil
                    self.finishStart()
                } else if Date() >= deadline {
                    self.aliveTimer?.invalidate()
                    self.aliveTimer = nil
                    self.teardown(
                        status: .failed(
                            EqualizerAudioError.aggregateNotReady.localizedDescription
                        )
                    )
                }
            }
        }
    }

    @available(macOS 14.2, *)
    private func finishStart() {
        guard aggregateID != AudioObjectID(kAudioObjectUnknown),
              tapID != AudioObjectID(kAudioObjectUnknown) else { return }
        aliveTimer?.invalidate()
        aliveTimer = nil

        do {
            let format = try EqualizerAudio.tapFormat(tapID)
            guard EqualizerAudio.isStereoFloat(format) else {
                throw EqualizerAudioError.unsupportedFormat(
                    "the tap is not stereo float audio"
                )
            }
            let interleaved = EqualizerAudio.isInterleaved(format)
            let bass = BeatBassFilter(sampleRate: format.mSampleRate)
            let signal = self.signal
            var createdProc: AudioDeviceIOProcID?
            let ioStatus = AudioDeviceCreateIOProcIDWithBlock(
                &createdProc,
                aggregateID,
                nil
            ) { _, input, _, _, _ in
                BeatListener.read(
                    input,
                    interleaved: interleaved,
                    bass: bass,
                    into: signal
                )
            }
            guard ioStatus == noErr, let createdProc else {
                throw EqualizerAudioError.ioProc(ioStatus)
            }
            ioProcID = createdProc
            let startStatus = AudioDeviceStart(aggregateID, createdProc)
            guard startStatus == noErr else {
                throw EqualizerAudioError.deviceStart(startStatus)
            }

            status = .running(tappedNames)
            startMonitoring()
        } catch {
            teardown(status: .failed(error.localizedDescription))
        }
    }

    /// Reads the tap's two channels without writing anything back. The peak
    /// drives the glow's strength; the low-passed peak drives its beat.
    nonisolated static func read(
        _ input: UnsafePointer<AudioBufferList>,
        interleaved: Bool,
        bass: BeatBassFilter,
        into signal: BeatSignal
    ) {
        let list = UnsafeMutableAudioBufferListPointer(
            UnsafeMutablePointer(mutating: input)
        )
        var peak: Float = 0
        var bassPeak: Float = 0

        if interleaved {
            guard !list.isEmpty, let raw = list[0].mData else { return }
            let frames = Int(list[0].mDataByteSize) / 8
            guard frames > 0 else { return }
            let samples = raw.assumingMemoryBound(to: Float.self)
            for frame in 0..<frames {
                let left = samples[frame * 2]
                let right = samples[frame * 2 + 1]
                peak = max(peak, max(abs(left), abs(right)))
                bassPeak = max(bassPeak, abs(bass.step((left + right) / 2)))
            }
        } else {
            guard list.count >= 2,
                  let rawLeft = list[0].mData,
                  let rawRight = list[1].mData else { return }
            let frames = Int(list[0].mDataByteSize) / 4
            guard frames > 0 else { return }
            let left = rawLeft.assumingMemoryBound(to: Float.self)
            let right = rawRight.assumingMemoryBound(to: Float.self)
            for frame in 0..<frames {
                peak = max(peak, max(abs(left[frame]), abs(right[frame])))
                bassPeak = max(bassPeak, abs(bass.step((left[frame] + right[frame]) / 2)))
            }
        }
        signal.ingest(peak: peak, bass: bassPeak)
    }

    /// Silence is normal in an intro, a breakdown or a pause, so only a long
    /// silence while the player says it is playing is reported as a permission
    /// problem. The tap stays up; sound brings the page back to running.
    private func startMonitoring() {
        monitorTimer?.invalidate()
        silentSeconds = 0
        monitorTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.signal.consumeSignal() {
                    self.silentSeconds = 0
                    if self.status == .noAudioPermission {
                        self.status = .running(self.tappedNames)
                    }
                    return
                }
                guard self.player.track?.isPlaying == true else {
                    self.silentSeconds = 0
                    return
                }
                self.silentSeconds += 0.5
                if self.silentSeconds >= 8, self.status != .noAudioPermission {
                    self.status = .noAudioPermission
                }
            }
        }
    }

    private func teardown(status next: Status) {
        monitorTimer?.invalidate()
        monitorTimer = nil
        aliveTimer?.invalidate()
        aliveTimer = nil
        silentSeconds = 0

        if let ioProcID, aggregateID != AudioObjectID(kAudioObjectUnknown) {
            AudioDeviceStop(aggregateID, ioProcID)
            AudioDeviceDestroyIOProcID(aggregateID, ioProcID)
        }
        if aggregateID != AudioObjectID(kAudioObjectUnknown) {
            AudioHardwareDestroyAggregateDevice(aggregateID)
        }
        if #available(macOS 14.2, *),
           tapID != AudioObjectID(kAudioObjectUnknown) {
            AudioHardwareDestroyProcessTap(tapID)
        }
        ioProcID = nil
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
        listeningProcesses = []
        tappedNames = ""
        status = next
    }
}

/// The one-pole low-pass that turns the tap's mix into the part a kick lives
/// in. Only the audio thread touches its state.
final class BeatBassFilter {
    private var state: Float = 0
    private let coefficient: Float

    init(sampleRate: Double) {
        coefficient = sampleRate > 0
            ? Float(1 - exp(-2 * Double.pi * 110 / sampleRate))
            : 0.014
    }

    func step(_ sample: Float) -> Float {
        state += coefficient * (sample - state)
        return state
    }
}
