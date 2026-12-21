import AppKit
import Combine
import CoreAudio
import Foundation

// MARK: - Controller

/// Owns the process tap for Music and Spotify. It is deliberately opt-in and
/// only taps those two bundle identifiers; the rest of system audio is left
/// alone. If the tap starts but no samples arrive while a player says it is
/// playing, the tap is torn down and the original audio comes back.
@MainActor
final class SoundEqualizer: ObservableObject {
    enum Status: Equatable {
        case off
        case waiting
        case starting
        case running(String)
        case noAudioPermission
        case failed(String)
    }

    @Published private(set) var status: Status = .off

    private let settings: AppSettings
    private let player: NowPlayingService
    private var cancellables: Set<AnyCancellable> = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var routeListener: AudioObjectPropertyListenerBlock?
    private var routeAddress = EqualizerAudio.address(kAudioHardwarePropertyDefaultOutputDevice)

    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var ioProcID: AudioDeviceIOProcID?
    private var dsp: EqualizerDSP?
    private var activeIdentity: TapIdentity?
    private var monitorTimer: Timer?
    private var aliveTimer: Timer?
    private var reconcileTimer: Timer?
    private var silentSeconds: Double = 0
    private var lastRenderCount: UInt64 = 0
    private var stalledChecks = 0
    private var pendingPlayers: [PlayerProcess] = []

    private var setupPlayers: [PlayerProcess] = []
    private var setupTapped: [(PlayerProcess, AudioObjectID)] = []
    private var setupProbe = false
    private var setupOutputDevice = AudioDeviceID(kAudioObjectUnknown)
    /// Only an explicit page/app activation may create a tap. The periodic
    /// reconcile must not make a check that merely constructs the Dashboard
    /// prompt for system audio on its own.
    private var activated = false

    init(settings: AppSettings, player: NowPlayingService) {
        self.settings = settings
        self.player = player

        settings.$equalizerEnabled
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] enabled in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if enabled {
                        self.activated = true
                        self.startIfPossible()
                    } else {
                        self.activated = false
                        self.stop(status: .off)
                    }
                }
            }
            .store(in: &cancellables)

        settings.$equalizerBands
            .removeDuplicates()
            .sink { [weak self] bands in
                self?.updateDSP(bands: bands, preamp: self?.settings.equalizerPreamp ?? 0)
            }
            .store(in: &cancellables)

        settings.$equalizerPreamp
            .removeDuplicates()
            .sink { [weak self] preamp in
                self?.updateDSP(bands: self?.settings.equalizerBands ?? [], preamp: preamp)
            }
            .store(in: &cancellables)

        player.$track
            // A paused player can be running before its audio process is
            // ready. Play/pause is therefore part of the signature, not only
            // the source, so pressing play can create the tap.
            .map { track in "\(track?.source.name ?? "none"):\(track?.isPlaying == true)" }
            .removeDuplicates()
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self, self.settings.equalizerEnabled else { return }
                    self.startIfPossible()
                }
            }
            .store(in: &cancellables)

        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self, self.settings.equalizerEnabled else { return }
                    self.startIfPossible()
                }
            }
            workspaceObservers.append(token)
        }

        installRouteListener()

        // A second player can become audible without changing the selected
        // track's source. Re-resolving the process set periodically is cheap
        // and lets the tap add it without waiting for a UI event.
        reconcileTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.activated, self.settings.equalizerEnabled else { return }
                switch self.status {
                case .running, .waiting:
                    self.startIfPossible()
                case .off, .starting, .noAudioPermission, .failed:
                    break
                }
            }
        }
    }

    /// Called when the Sound page opens or the app starts with the setting on.
    func activate() {
        guard settings.equalizerEnabled else {
            activated = false
            if status != .off { stop(status: .off) }
            return
        }
        activated = true
        startIfPossible()
    }

    /// A deliberate retry from the page. It tears down a failed attempt first,
    /// so a denied permission can be corrected without relaunching.
    func retry() {
        guard settings.equalizerEnabled else {
            status = .off
            return
        }
        stop(status: .starting)
        startIfPossible()
    }

    func shutdown() {
        activated = false
        reconcileTimer?.invalidate()
        reconcileTimer = nil
        stop(status: .off)
        cancellables.removeAll()
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()
        if let routeListener {
            AudioObjectRemovePropertyListenerBlock(
                EqualizerAudio.system,
                &routeAddress,
                DispatchQueue.main,
                routeListener
            )
            self.routeListener = nil
        }
    }

    private func updateDSP(bands: [Double], preamp: Double) {
        dsp?.update(gains: bands, preampDB: preamp)
    }

    private struct PlayerProcess {
        let source: PlaybackSource
        let pid: pid_t
    }

    /// What the current tap actually covers. Comparing this value type is
    /// clearer than a joined string, and it deliberately excludes a running
    /// player whose process object was not resolvable.
    private struct TapIdentity: Equatable {
        struct Entry: Equatable {
            let source: PlaybackSource
            let process: AudioObjectID
        }

        let entries: [Entry]

        init(_ tapped: [(PlayerProcess, AudioObjectID)]) {
            entries = tapped.map { Entry(source: $0.0.source, process: $0.1) }
        }

        var label: String {
            entries.map(\.source.name).joined(separator: " and ")
        }
    }

    private func runningPlayers() -> [PlayerProcess] {
        var players: [PlayerProcess] = []
        let sources: [(PlaybackSource, String)] = [
            (.music, "com.apple.Music"),
            (.spotify, "com.spotify.client")
        ]
        for (source, bundleID) in sources {
            guard let app = NSRunningApplication
                .runningApplications(withBundleIdentifier: bundleID)
                .first(where: { !$0.isTerminated }) else { continue }
            players.append(PlayerProcess(source: source, pid: app.processIdentifier))
        }
        return players
    }

    /// Only apps with a real Core Audio process can be tapped. The restart
    /// signature is built from that set, not from every running player, or a
    /// second player that becomes audible would look already covered.
    private func resolvedProcesses(
        _ players: [PlayerProcess]
    ) -> [(PlayerProcess, AudioObjectID)] {
        players.compactMap { player in
            guard let process = EqualizerAudio.processObject(for: player.pid) else { return nil }
            return (player, process)
        }
    }

    private func startIfPossible() {
        guard settings.equalizerEnabled else { return }
        // A denied permission or a hardware failure waits for the page's
        // explicit Try Again; background events must not re-prompt on their own.
        switch status {
        case .noAudioPermission, .failed:
            return
        case .off, .waiting, .starting, .running:
            break
        }
        guard #available(macOS 14.2, *) else {
            status = .failed(EqualizerAudioError.unavailable.localizedDescription)
            return
        }

        let players = runningPlayers()
        guard !players.isEmpty else {
            stop(status: .waiting)
            return
        }
        let tapped = resolvedProcesses(players)
        guard !tapped.isEmpty else {
            stop(status: .waiting)
            return
        }
        if activeIdentity == TapIdentity(tapped),
           aggregateID != AudioObjectID(kAudioObjectUnknown) {
            return
        }
        start(players, probeOnly: true)
    }

    @available(macOS 14.2, *)
    private func start(_ players: [PlayerProcess], probeOnly: Bool) {
        stop(status: .starting)

        let tapped = resolvedProcesses(players)
        guard !tapped.isEmpty else {
            status = .waiting
            return
        }

        do {
            let outputDevice = try EqualizerAudio.defaultOutputDevice()
            let outputUID = try EqualizerAudio.deviceUID(outputDevice)
            let description = CATapDescription(
                stereoMixdownOfProcesses: tapped.map(\.1)
            )
            let tapUUID = UUID()
            description.uuid = tapUUID
            description.isPrivate = true
            // The first tap is unmuted and only checks for real samples. Once
            // that passes, a second, muted tap is created for the EQ. A denied
            // permission can therefore never silence the player.
            description.muteBehavior = probeOnly ? .unmuted : .mutedWhenTapped

            var createdTap = AudioObjectID(kAudioObjectUnknown)
            let tapStatus = AudioHardwareCreateProcessTap(description, &createdTap)
            guard tapStatus == noErr, createdTap != AudioObjectID(kAudioObjectUnknown) else {
                throw EqualizerAudioError.tap(tapStatus)
            }
            // Own the tap immediately. If the aggregate or a later step fails,
            // stop() is the one teardown path and the system object is not
            // leaked behind a local variable.
            tapID = createdTap

            let aggregate: [String: Any] = [
                kAudioAggregateDeviceNameKey: "Notch Player Equalizer",
                kAudioAggregateDeviceUIDKey: "np-equalizer-\(UUID().uuidString)",
                kAudioAggregateDeviceMainSubDeviceKey: outputUID,
                kAudioAggregateDeviceIsPrivateKey: true,
                kAudioAggregateDeviceIsStackedKey: false,
                kAudioAggregateDeviceTapAutoStartKey: true,
                kAudioAggregateDeviceSubDeviceListKey: [[
                    kAudioSubDeviceUIDKey: outputUID
                ]],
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

            setupPlayers = players
            setupTapped = tapped
            setupProbe = probeOnly
            setupOutputDevice = outputDevice

            if EqualizerAudio.isAlive(createdAggregate) {
                finishStart()
            } else {
                waitForAggregate()
            }
        } catch {
            stop(status: .failed(error.localizedDescription))
        }
    }

    /// Creating an aggregate returns before it is ready. Polling here keeps
    /// the main run loop free; the three-second window is generous because it
    /// no longer costs the interface any frames.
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
                    self.stop(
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
              tapID != AudioObjectID(kAudioObjectUnknown),
              !setupTapped.isEmpty else { return }
        aliveTimer?.invalidate()
        aliveTimer = nil

        do {
            let tapFormat = try EqualizerAudio.tapFormat(tapID)
            let outputFormat = try EqualizerAudio.outputFormat(aggregateID)
            guard EqualizerAudio.isStereoFloat(tapFormat),
                  EqualizerAudio.isStereoFloat(outputFormat),
                  abs(tapFormat.mSampleRate - outputFormat.mSampleRate) < 1 else {
                let detail = "\(Int(tapFormat.mChannelsPerFrame)) ch tap at \(Int(tapFormat.mSampleRate)) Hz, "
                    + "\(Int(outputFormat.mChannelsPerFrame)) ch output at \(Int(outputFormat.mSampleRate)) Hz"
                throw EqualizerAudioError.unsupportedFormat(detail)
            }

            // The aggregate's input streams are the physical device's own
            // inputs followed by the tap's. The device's count is therefore
            // both the first tap stream and the first tap buffer; this is more
            // reliable than inferring the tap's stream count from its format.
            let deviceInputs = EqualizerAudio.inputStreamCount(setupOutputDevice)
            let aggregateInputs = EqualizerAudio.inputStreamCount(aggregateID)
            let inputOffset = min(max(deviceInputs, 0), max(aggregateInputs, 0))
            let renderer = EqualizerDSP(
                sampleRate: tapFormat.mSampleRate,
                inputInterleaved: EqualizerAudio.isInterleaved(tapFormat),
                outputInterleaved: EqualizerAudio.isInterleaved(outputFormat),
                inputBufferOffset: inputOffset
            )
            renderer.update(gains: settings.equalizerBands, preampDB: settings.equalizerPreamp)

            let probeOnly = setupProbe
            var createdProc: AudioDeviceIOProcID?
            let ioStatus = AudioDeviceCreateIOProcIDWithBlock(
                &createdProc,
                aggregateID,
                nil
            ) { _, input, _, output, _ in
                if probeOnly {
                    renderer.renderProbe(input: input, output: output)
                } else {
                    renderer.render(input: input, output: output)
                }
            }
            guard ioStatus == noErr, let createdProc else {
                throw EqualizerAudioError.ioProc(ioStatus)
            }
            ioProcID = createdProc
            EqualizerAudio.enableOnlyTapInputStreams(
                device: aggregateID,
                ioProc: createdProc,
                firstTapStream: inputOffset
            )

            let startStatus = AudioDeviceStart(aggregateID, createdProc)
            guard startStatus == noErr else {
                throw EqualizerAudioError.deviceStart(startStatus)
            }

            dsp = renderer
            let identity = TapIdentity(setupTapped)
            activeIdentity = identity
            if probeOnly {
                pendingPlayers = setupPlayers
                status = .starting
                startProbeMonitoring()
            } else {
                status = .running(identity.label)
                startLivenessMonitoring()
            }
            clearSetup()
        } catch {
            stop(status: .failed(error.localizedDescription))
        }
    }

    private func clearSetup() {
        setupPlayers = []
        setupTapped = []
        setupProbe = false
        setupOutputDevice = AudioDeviceID(kAudioObjectUnknown)
    }

    private func stop(status next: Status) {
        monitorTimer?.invalidate()
        monitorTimer = nil
        aliveTimer?.invalidate()
        aliveTimer = nil
        silentSeconds = 0
        lastRenderCount = 0
        stalledChecks = 0
        clearSetup()

        if let ioProcID, aggregateID != AudioObjectID(kAudioObjectUnknown) {
            AudioDeviceStop(aggregateID, ioProcID)
            AudioDeviceDestroyIOProcID(aggregateID, ioProcID)
        }
        if aggregateID != AudioObjectID(kAudioObjectUnknown) {
            AudioHardwareDestroyAggregateDevice(aggregateID)
        }
        if #available(macOS 14.2, *), tapID != AudioObjectID(kAudioObjectUnknown) {
            AudioHardwareDestroyProcessTap(tapID)
        }
        ioProcID = nil
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
        dsp = nil
        activeIdentity = nil
        pendingPlayers = []
        if status != next { status = next }
    }

    /// An unmuted tap is running in this phase, so the page can wait as long
    /// as it needs to for playback or a permission decision. The player's own
    /// audio is untouched until the muted tap takes over.
    private func startProbeMonitoring() {
        monitorTimer?.invalidate()
        silentSeconds = 0
        monitorTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkProbe()
            }
        }
    }

    private func checkProbe() {
        guard #available(macOS 14.2, *) else {
            stop(status: .failed(EqualizerAudioError.unavailable.localizedDescription))
            return
        }
        guard let dsp, !pendingPlayers.isEmpty else {
            monitorTimer?.invalidate()
            monitorTimer = nil
            return
        }
        if dsp.consumeSignal() {
            let players = pendingPlayers
            monitorTimer?.invalidate()
            monitorTimer = nil
            stop(status: .starting)
            start(players, probeOnly: false)
            return
        }
        guard player.track?.isPlaying == true else {
            silentSeconds = 0
            if status != .waiting { status = .waiting }
            return
        }
        silentSeconds += 0.5
        // A silent intro is not a denied permission. The probe's tap is
        // unmuted, so keep it alive and keep listening even after showing the
        // permission hint; the moment real samples arrive, the muted EQ tap
        // takes over. Only an explicit Try Again or turning the switch off
        // tears this probe down.
        if silentSeconds >= 8, status != .noAudioPermission {
            status = .noAudioPermission
        }
    }

    /// Once the muted tap is running, silence is normal: an intro, a breakdown
    /// or a paused player all produce zero samples. The only trustworthy
    /// failure signal is the IOProc itself stopping, so watch its heartbeat
    /// instead of the programme material.
    private func startLivenessMonitoring() {
        monitorTimer?.invalidate()
        lastRenderCount = dsp?.renderCount() ?? 0
        stalledChecks = 0
        monitorTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkLiveness()
            }
        }
    }

    private func checkLiveness() {
        guard let dsp else {
            monitorTimer?.invalidate()
            monitorTimer = nil
            return
        }
        let count = dsp.renderCount()
        if count != lastRenderCount {
            lastRenderCount = count
            stalledChecks = 0
            return
        }
        stalledChecks += 1
        if stalledChecks >= 6 {
            stop(status: .failed("The output device stopped sending audio. Try again."))
        }
    }

    private func installRouteListener() {
        var address = EqualizerAudio.address(kAudioHardwarePropertyDefaultOutputDevice)
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.restartForRouteChange()
            }
        }
        let status = AudioObjectAddPropertyListenerBlock(
            EqualizerAudio.system,
            &address,
            DispatchQueue.main,
            listener
        )
        guard status == noErr else { return }
        routeAddress = address
        routeListener = listener
    }

    /// A new output needs a new aggregate, but a failed or permission-denied
    /// state must stay put until the user asks for another attempt. Otherwise
    /// plugging in headphones would silently re-prompt for system audio.
    private func restartForRouteChange() {
        guard activated, settings.equalizerEnabled else { return }
        switch status {
        case .running, .waiting:
            stop(status: .starting)
            startIfPossible()
        case .off, .starting, .noAudioPermission, .failed:
            break
        }
    }
}