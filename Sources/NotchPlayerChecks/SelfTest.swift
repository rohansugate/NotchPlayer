#if DEBUG
import AppKit
import Combine
import CoreAudio
import CryptoKit
import Foundation
import SwiftUI
@testable import NotchPlayerCore

/// Headless checks with a real exit code. Run with `--selftest` (the stub must
/// be listening on 127.0.0.1:8787).
enum SelfTest {
    private static var failures: [String] = []

    static func run() -> Int32 {
        print("NotchPlayer selftest")

        checkTypography()
        checkSound()
        checkScreens()
        checkIsland()
        checkIslandShapeSwitch()
        checkLyricsDesktop()
        checkLyrics()
        checkLyricsCache()
        checkNetEase()
        checkKugou()
        checkWordTiming()
        checkIntro()
        checkCollage()
        checkCollageSheet()
        checkPalette()
        checkTrackParsing()
        checkClock()
        checkSyncLine()
        checkLyricOffset()
        checkLocalLyrics()
        checkDashboardColor()
        checkWrapping()
        checkFlowersPalettes()
        checkLyricAccent()
        checkStars()
        checkCrawl()
        checkCJKSplit()
        checkChineseSplit()
        checkChineseCorpus()
        checkRightToLeft()
        MainActor.assumeIsolated {
            checkDrawnStyles()
            checkCloudsSky()
            checkArcadeScreen()
            checkAlbumBackdrop()
            checkCloudsStyleCard()
            checkAlbumBackdropUI()
            checkKeyShortcuts()
            checkKeysPageUI()
            checkHeadphones()
            checkHeadphonesPageUI()
            checkWallpapers()
            checkWallpapersPageUI()
            checkBeatGlow()
            checkVisualMatrix()
        }
        checkScriptsCompile()
        checkStub()

        if failures.isEmpty {
            print("selftest ok")
            return 0
        }
        print("selftest FAILED: \(failures.joined(separator: ", "))")
        return 1
    }

    // MARK: - Checks

    /// Every bundled face has to travel with the app: Playfair Display Bold
    /// for the garden's words, DM Mono's regular and medium faces for the
    /// interface, Monoton for Neon Title, Sniglet for Clouds and Press Start 2P
    /// for Arcade. A missing face would silently fall back to a system font.
    private static func checkTypography() {
        AppTypography.register()

        let display = NSFont(name: AppTypography.letterName, size: 48)
        expect("Playfair Display Bold ships with the app", display != nil)
        expect(
            "Playfair Display is a bold face",
            display?.fontDescriptor.symbolicTraits.contains(.bold) == true
        )
        expect(
            "Playfair Display keeps its family name",
            display?.familyName == "Playfair Display",
            "got \(display?.familyName ?? "nil")"
        )

        let neon = NSFont(name: AppTypography.neonName, size: 48)
        expect("Monoton ships with the app", neon != nil)
        expect(
            "Monoton keeps its family name",
            neon?.familyName == "Monoton",
            "got \(neon?.familyName ?? "nil")"
        )

        let cloud = NSFont(name: AppTypography.cloudName, size: 48)
        expect("Sniglet ships with the app", cloud != nil)
        expect(
            "Sniglet keeps its family name",
            cloud?.familyName == "Sniglet",
            "got \(cloud?.familyName ?? "nil")"
        )

        let arcade = NSFont(name: AppTypography.arcadeName, size: 48)
        expect("Press Start 2P ships with the app", arcade != nil)
        expect(
            "Press Start 2P keeps its family name",
            arcade?.familyName == "Press Start 2P",
            "got \(arcade?.familyName ?? "nil")"
        )
        expect(
            "Clouds and Arcade use different faces",
            cloud?.fontName != arcade?.fontName
        )

        let mono = NSFont(name: AppTypography.interfaceName, size: 12)
        let medium = NSFont(name: AppTypography.interfaceMediumName, size: 12)
        expect("DM Mono regular ships with the app", mono != nil)
        expect("DM Mono medium ships with the app", medium != nil)
        expect(
            "DM Mono keeps its family name",
            mono?.familyName == "DM Mono",
            "got \(mono?.familyName ?? "nil")"
        )
        expect(
            "DM Mono medium is its own face",
            medium.map { $0.fontName != mono?.fontName } ?? false
        )
        if let mono {
            let narrow = ("iiii" as NSString).size(withAttributes: [.font: mono]).width
            let wide = ("mmmm" as NSString).size(withAttributes: [.font: mono]).width
            expect(
                "DM Mono is monospaced",
                abs(narrow - wide) < 0.01,
                "\(narrow) vs \(wide)"
            )
        }
        expect("the bundled typography resolves", AppTypography.isAvailable)
    }

    /// The Sound page's persisted curve has to agree with the DSP's five
    /// bands, and a preset has to be a real set of gains rather than a label.
    private static func checkSound() {
        expect("sound: five bands", EqualizerBand.allCases.count == 5)
        expect(
            "sound: the bands run low to high",
            zip(EqualizerBand.allCases, EqualizerBand.allCases.dropFirst())
                .allSatisfy { $0.frequency < $1.frequency },
            "\(EqualizerBand.allCases.map(\.frequency))"
        )
        expect(
            "sound: every band has a name and a frequency label",
            EqualizerBand.allCases.allSatisfy {
                !$0.title.isEmpty && !$0.frequencyLabel.isEmpty && !$0.detail.isEmpty
            }
        )
        expect(
            "sound: every preset is five gains inside the range",
            EqualizerPreset.allCases.allSatisfy { preset in
                preset.gains.count == 5
                    && preset.gains.allSatisfy { (-12...12).contains($0) }
            }
        )
        expect(
            "sound: the presets are distinct curves",
            Set(EqualizerPreset.allCases.map(\.gains)).count == EqualizerPreset.allCases.count
        )

        // A flat peaking biquad has to be an identity: otherwise simply
        // opening the equalizer would colour a flat curve.
        let flat = EqualizerDSP.coefficients(
            frequency: EqualizerBand.mid.frequency,
            gainDB: 0,
            sampleRate: 48_000
        )
        expect(
            "sound: a flat band is an identity filter",
            abs(flat.b0 - 1) < 0.0001 && abs(flat.b1 - flat.a1) < 0.0001
                && abs(flat.b2 - flat.a2) < 0.0001,
            "\(flat)"
        )
        let boosted = EqualizerDSP.coefficients(
            frequency: EqualizerBand.mid.frequency,
            gainDB: 6,
            sampleRate: 48_000
        )
        expect(
            "sound: a boosted band is not a flat filter",
            boosted.b0 > 1 && boosted.b0 != flat.b0,
            "\(boosted)"
        )

        MainActor.assumeIsolated {
            let settings = AppSettings.shared
            let previousEnabled = settings.equalizerEnabled
            let previousPreset = settings.equalizerPreset
            let previousBands = settings.equalizerBands
            let previousPreamp = settings.equalizerPreamp
            defer {
                settings.equalizerPreamp = previousPreamp
                for band in EqualizerBand.allCases {
                    settings.setEqualizerGain(previousBands[band.rawValue], for: band)
                }
                if let previousPreset {
                    settings.applyEqualizerPreset(previousPreset)
                }
                settings.equalizerEnabled = previousEnabled
            }

            settings.applyEqualizerPreset(.bass)
            expect(
                "sound: a preset writes its curve",
                settings.equalizerPreset == .bass
                    && settings.equalizerBands == EqualizerPreset.bass.gains
            )

            settings.setEqualizerGain(2, for: .air)
            expect(
                "sound: moving one band turns the preset into Custom",
                settings.equalizerPreset == nil
                    && settings.equalizerBands[EqualizerBand.air.rawValue] == 2
            )
            settings.setEqualizerGain(99, for: .sub)
            settings.setEqualizerGain(-99, for: .low)
            expect(
                "sound: a band is clamped to its range",
                settings.equalizerBands[EqualizerBand.sub.rawValue] == 12
                    && settings.equalizerBands[EqualizerBand.low.rawValue] == -12
            )

            settings.equalizerPreamp = 5
            expect("sound: the preamp never boosts", settings.equalizerPreamp == 0)
            settings.equalizerPreamp = -99
            expect("sound: the preamp stops at -12", settings.equalizerPreamp == -12)
            settings.equalizerPreamp = -5.3
            expect(
                "sound: the preamp keeps half-decibel steps",
                settings.equalizerPreamp == -5.5,
                "\(settings.equalizerPreamp)"
            )

            settings.resetEqualizer()
            expect(
                "sound: reset returns to flat with no preamp",
                settings.equalizerPreset == .flat
                    && settings.equalizerBands == EqualizerPreset.flat.gains
                    && settings.equalizerPreamp == 0
            )
        }

        checkEqualizerRender()
    }

    /// The render callback is the only place the curve is heard, so it is run
    /// on real buffers: a flat curve has to pass the signal untouched, a
    /// boosted band has to measure near its decibels, and a duplex device's
    /// leading input buffers must be skipped for the tap's trailing ones.
    private static func checkEqualizerRender() {
        let rate = 48_000.0
        let frames = 4_096
        let tone = (0..<frames).map { frame -> Float in
            Float(sin(2 * Double.pi * 1_000 * Double(frame) / rate)) * 0.1
        }

        func render(
            gains: [Double],
            preamp: Double = 0,
            input: [[Float]],
            offset: Int
        ) -> [Float]? {
            let dsp = EqualizerDSP(
                sampleRate: rate,
                inputInterleaved: false,
                outputInterleaved: false,
                inputBufferOffset: offset
            )
            dsp.update(gains: gains, preampDB: preamp)
            let (inputList, inputMemory) = soundBufferList(input)
            defer { inputMemory.forEach { $0.deallocate() }; free(inputList.unsafeMutablePointer) }
            let (outputList, outputMemory) = soundBufferList(input.map { Array(repeating: 0, count: $0.count) })
            defer { outputMemory.forEach { $0.deallocate() }; free(outputList.unsafeMutablePointer) }

            dsp.render(
                input: UnsafePointer(inputList.unsafeMutablePointer),
                output: outputList.unsafeMutablePointer
            )
            // The offset belongs to the input layout (the tap trails the
            // device's own inputs); the equalized output is always channels
            // zero and one.
            let channel = outputMemory[0].assumingMemoryBound(to: Float.self)
            return (0..<frames).map { channel[$0] }
        }

        func rms(_ samples: [Float]) -> Double {
            let tail = samples.suffix(samples.count / 2)
            guard !tail.isEmpty else { return 0 }
            let sum = tail.reduce(0.0) { $0 + Double($1 * $1) }
            return (sum / Double(tail.count)).squareRoot()
        }

        let flat = render(gains: EqualizerPreset.flat.gains, input: [tone, tone], offset: 0)
        expect(
            "sound: a flat curve passes the signal through",
            flat != nil && zip(flat!, tone).allSatisfy { abs($0 - $1) < 0.0001 },
            flat.map { "rms \(rms($0))" } ?? "no render"
        )

        let boosted = render(gains: [0, 0, 12, 0, 0], input: [tone, tone], offset: 0)
        let ratio = (boosted.map(rms) ?? 0) / rms(tone)
        expect(
            "sound: a +12 dB band measures near four times the level",
            ratio > 3.3 && ratio < 4.6,
            String(format: "%.2f× at 1 kHz", ratio)
        )

        let cut = render(gains: [0, 0, -12, 0, 0], input: [tone, tone], offset: 0)
        let cutRatio = (cut.map(rms) ?? 0) / rms(tone)
        expect(
            "sound: a -12 dB band lowers the level",
            cutRatio < 0.4 && cutRatio > 0.1,
            String(format: "%.2f× at 1 kHz", cutRatio)
        )

        // A duplex interface: two silent hardware inputs, then the tap.
        let silent = Array(repeating: Float(0), count: frames)
        let offsetRender = render(
            gains: EqualizerPreset.flat.gains,
            input: [silent, silent, tone, tone],
            offset: 2
        )
        expect(
            "sound: the tap's buffers are the trailing ones",
            offsetRender != nil
                && zip(offsetRender!, tone).allSatisfy { abs($0 - $1) < 0.0001 },
            offsetRender.map { "rms \(rms($0))" } ?? "no render"
        )

        let attenuated = render(
            gains: EqualizerPreset.flat.gains,
            preamp: -6,
            input: [tone, tone],
            offset: 0
        )
        let preampRatio = (attenuated.map(rms) ?? 0) / rms(tone)
        expect(
            "sound: the preamp lowers the whole signal",
            preampRatio > 0.45 && preampRatio < 0.56,
            String(format: "%.2f× at -6 dB", preampRatio)
        )

        // The permission probe must both notice real audio and keep the
        // aggregate silent, or the verification pass would be heard twice.
        let probe = EqualizerDSP(
            sampleRate: rate,
            inputInterleaved: false,
            outputInterleaved: false,
            inputBufferOffset: 0
        )
        let (probeIn, probeInMemory) = soundBufferList([tone, tone])
        defer { probeInMemory.forEach { $0.deallocate() }; free(probeIn.unsafeMutablePointer) }
        let (probeOut, probeOutMemory) = soundBufferList([silent, silent])
        defer { probeOutMemory.forEach { $0.deallocate() }; free(probeOut.unsafeMutablePointer) }
        probe.renderProbe(
            input: UnsafePointer(probeIn.unsafeMutablePointer),
            output: probeOut.unsafeMutablePointer
        )
        let probeOutput = probeOutMemory[0].assumingMemoryBound(to: Float.self)
        expect(
            "sound: the permission probe hears audio without echoing it",
            probe.consumeSignal()
                && (0..<frames).allSatisfy { probeOutput[$0] == 0 },
            "probe output was not silent"
        )
        expect(
            "sound: the audio callback has a liveness heartbeat",
            probe.renderCount() > 0,
            "no callback counted"
        )

        let quiet = render(gains: EqualizerPreset.flat.gains, input: [silent, silent], offset: 0)
        let dsp = EqualizerDSP(
            sampleRate: rate,
            inputInterleaved: false,
            outputInterleaved: false,
            inputBufferOffset: 0
        )
        dsp.update(gains: EqualizerPreset.flat.gains, preampDB: 0)
        let (quietIn, quietInMemory) = soundBufferList([silent, silent])
        defer { quietInMemory.forEach { $0.deallocate() }; free(quietIn.unsafeMutablePointer) }
        let (quietOut, quietOutMemory) = soundBufferList([silent, silent])
        defer { quietOutMemory.forEach { $0.deallocate() }; free(quietOut.unsafeMutablePointer) }
        dsp.render(
            input: UnsafePointer(quietIn.unsafeMutablePointer),
            output: quietOut.unsafeMutablePointer
        )
        expect(
            "sound: silence is not mistaken for a working tap",
            quiet != nil && !dsp.consumeSignal(),
            "silent buffers reported signal"
        )
    }

    /// A small AudioBufferList over real sample memory, one buffer per channel.
    private static func soundBufferList(
        _ channels: [[Float]]
    ) -> (UnsafeMutableAudioBufferListPointer, [UnsafeMutableRawPointer]) {
        let list = AudioBufferList.allocate(maximumBuffers: max(channels.count, 1))
        var memory: [UnsafeMutableRawPointer] = []
        for (index, channel) in channels.enumerated() {
            let bytes = max(channel.count, 1) * MemoryLayout<Float>.size
            let raw = UnsafeMutableRawPointer.allocate(
                byteCount: bytes,
                alignment: MemoryLayout<Float>.alignment
            )
            let samples = raw.bindMemory(to: Float.self, capacity: max(channel.count, 1))
            for (position, value) in channel.enumerated() { samples[position] = value }
            list[index] = AudioBuffer(
                mNumberChannels: 1,
                mDataByteSize: UInt32(channel.count * MemoryLayout<Float>.size),
                mData: raw
            )
            memory.append(raw)
        }
        return (list, memory)
    }

    private static func checkScreens() {
        guard let screen = ScreenChoice.preferred() else {
            fail("no screens")
            return
        }
        let notch = IslandMetrics.notchWidth(for: screen)
        print("screen frame=\(screen.frame) safeTop=\(screen.safeAreaInsets.top) notch=\(notch.map { String(format: "%.1f", $0) } ?? "none")")

        let stage = LyricsStageController.level.rawValue
        let icons = Int(CGWindowLevelForKey(.desktopIconWindow))
        let wallpaper = Int(CGWindowLevelForKey(.desktopWindow))
        expect("stage above the wallpaper", stage > wallpaper, "level \(stage)")
        expect("stage below the desktop icons", stage < icons, "level \(stage)")

        for shape in IslandShape.allCases {
            let metrics = IslandMetrics(screen: screen, shape: shape)
            for mode in [IslandMode.collapsed, .peek, .open] {
                let frame = metrics.frame(for: mode)
                print("\(shape.rawValue)/\(mode) -> \(frame)")
                if frame.width <= 0 || frame.height <= 0 {
                    fail("empty \(shape.rawValue) \(mode) frame")
                }
                if frame.maxY > screen.frame.maxY + 2 {
                    fail("\(shape.rawValue) \(mode) above the screen")
                }
            }

            if shape == .classic, let notch {
                let collapsed = metrics.frame(for: .collapsed)
                expect(
                    "classic collapsed has a hover margin",
                    collapsed.width > notch,
                    "bar \(collapsed.width) vs notch \(notch)"
                )
                let safe = max(screen.safeAreaInsets.top, 24)
                let peek = metrics.frame(for: .peek)
                expect(
                    "classic peek clears the notch",
                    peek.height >= safe + 42,
                    "height \(peek.height) vs notch \(safe)"
                )
                // The open card is sized to its content: 14 pt of padding
                // above and below, the small cover, the times row and the
                // transport.
                let open = metrics.frame(for: .open)
                // The card's own composition: the cover, the times row, the
                // transport and — where there is no band to sit in — the
                // page switcher under the card.
                let switcher = IslandMetrics.switcherInBand(notchHeight: metrics.notchHeight)
                    ? 0
                    : IslandCardMetrics.switcherUnderCard
                expect(
                    "classic open is the card plus the notch",
                    open.height == metrics.notchHeight + IslandCardMetrics.padding * 2
                        + metrics.cover.artSide
                        + IslandCardMetrics.belowCover + switcher,
                    "height \(open.height) vs notch \(metrics.notchHeight)"
                )
            }

            // Without a notch the content starts at the top edge: the peek
            // keeps its old size, and the open card adds room for the page
            // switcher it shows under the card there.
            if shape == .floating {
                expect(
                    "floating peek height",
                    metrics.frame(for: .peek).height == 42,
                    "\(metrics.frame(for: .peek).height)"
                )
                expect(
                    "floating open height",
                    metrics.frame(for: .open).height == 176,
                    "\(metrics.frame(for: .open).height)"
                )
            }
        }
    }

    /// The content has to be drawn below the physical notch, not just be
    /// measured there: render the real view and measure where its ink starts.
    private static func checkIsland() {
        MainActor.assumeIsolated {
            guard let screen = ScreenChoice.preferred() else {
                fail("no screens")
                return
            }
            // The same cover the rendered settings use, or the geometry and
            // the content could disagree.
            let metrics = IslandMetrics(
                screen: screen,
                shape: .classic,
                cover: AppSettings.shared.coverSize
            )
            let state = IslandState()
            state.notchInset = metrics.notchHeight

            // An open card survives a hover-out and a stray tap; only a peek
            // collapses when the pointer leaves.
            state.mode = .open
            state.hover(false, demo: false)
            expect("an open card stays through a hover-out", state.mode == .open)
            state.tap()
            expect("a stray tap keeps the open card", state.mode == .open)
            state.mode = .peek
            state.hover(false, demo: false)
            expect("a peek collapses when the pointer leaves", state.mode == .collapsed)
            let notch = Int(metrics.notchHeight.rounded())
            let player = NowPlayingService()
            let playerLyrics = LyricsService()
            print("island notch band \(notch) pt")

            for mode in [IslandMode.peek, .open] {
                state.mode = mode
                let frame = metrics.frame(for: mode)
                let view = IslandView(
                    player: player,
                    settings: AppSettings.shared,
                    state: state,
                    lyrics: playerLyrics,
                    headphones: HeadphonesMonitor()
                )
                .frame(width: frame.width, height: frame.height)
                .background(Color.black)

                guard let bitmap = renderBitmap(view) else {
                    fail("island \(mode) does not render")
                    continue
                }

                guard let ink = lightBounds(bitmap) else {
                    fail("island \(mode) draws nothing")
                    continue
                }

                // The page switcher may sit in the band as long as it stays
                // left of the notch; the notch itself and the margin under it
                // hold no ink at all.
                let margin = mode == .peek ? 8 : 12
                let notchLeft = Int((frame.width - (metrics.notchWidth ?? 0)) / 2)
                let notchRight = notchLeft + Int(metrics.notchWidth ?? 0)
                expect(
                    "island \(mode) notch is clear",
                    !hasInk(bitmap, x: notchLeft..<notchRight, y: 0..<notch),
                    "ink inside the notch"
                )
                expect(
                    "island \(mode) content is below the notch",
                    !hasInk(bitmap, x: 0..<Int(frame.width), y: notch..<(notch + margin)),
                    "ink within \(margin) pt under the notch"
                )
                expect(
                    "island \(mode) content stays inside",
                    ink.maxY <= Int(frame.height),
                    "ends at \(ink.maxY) pt in \(Int(frame.height))"
                )
            }
        }
    }

    /// Changing the island shape in the Dashboard must resize the panel right away,
    /// not a shape behind: the published value is emitted before it is stored.
    private static func checkIslandShapeSwitch() {
        MainActor.assumeIsolated {
            guard let screen = ScreenChoice.preferred() else {
                fail("no screens")
                return
            }
            let settings = AppSettings.shared
            let previous = settings.islandShape
            let controller = IslandController(
                player: NowPlayingService(),
                settings: settings,
                lyrics: LyricsService()
            )
            controller.show()
            defer {
                settings.islandShape = previous
                controller.hide()
            }

            let shape: IslandShape = previous == .classic ? .floating : .classic
            settings.islandShape = shape
            // The switch animates the panel; let the animation finish first.
            RunLoop.main.run(until: Date().addingTimeInterval(0.45))

            let expected = IslandMetrics(
                screen: screen,
                shape: shape,
                cover: settings.coverSize
            ).frame(for: .collapsed)
            expect(
                "shape switch lands at once",
                controller.frame == expected,
                "at \(controller.frame), expected \(expected)"
            )
        }
    }

    /// Wait for the window manager to move the stage between Spaces: a
    /// switch is animated, so this polls for a few seconds and returns the
    /// last look rather than trusting one fixed moment.
    private static func waitForSpaces<ID: Equatable>(
        _ wanted: [ID],
        spaces: () -> [ID]
    ) -> [ID] {
        let deadline = Date().addingTimeInterval(4)
        var current = spaces()
        while current != wanted && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            current = spaces()
        }
        return current
    }

    /// The desktop choice has to map onto real window behaviour on the lyrics
    /// stage (not the island, which stays everywhere), and SkyLight has to
    /// answer with a plausible desktop when it answers at all.
    private static func checkLyricsDesktop() {
        MainActor.assumeIsolated {
            // The choice has to reach the live stage, not just the enum.
            let settings = AppSettings.shared
            let previous = settings.lyricsDesktop
            let previousPinned = settings.pinnedSpace
            let previousDesktopLyrics = settings.showLyricsOnDesktop
            let previousAlbumArt = settings.albumArtMode
            let player = NowPlayingService()
            player.seedSample()
            let controller = LyricsStageController(
                player: player,
                lyrics: LyricsService(),
                settings: settings
            )
            defer {
                settings.lyricsDesktop = previous
                settings.pinnedSpace = previousPinned
                settings.showLyricsOnDesktop = previousDesktopLyrics
                settings.albumArtMode = previousAlbumArt
                controller.sync()
            }

            // The setting owns the panel: on shows it, off hides it even when
            // the panel was already ordered front. Album art is checked on its
            // own, so a saved art choice cannot keep the stage up here.
            settings.albumArtMode = .off
            settings.showLyricsOnDesktop = true
            controller.sync()
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            expect(
                "the stage shows when the desktop setting is on",
                controller.isVisible
            )
            if let panel = NSApp.windows.first(where: {
                $0.windowNumber == controller.windowNumber
            }) {
                let content = panel.contentView
                expect(
                    "the stage panel has a full content view",
                    content.map {
                        $0.frame.width == panel.contentLayoutRect.width
                            && $0.frame.height == panel.contentLayoutRect.height
                            && $0.frame.width > 1000
                    } == true,
                    "content \(String(describing: content?.frame)), panel \(panel.contentLayoutRect)"
                )
            } else {
                fail("the stage panel is not in the window list")
            }
            settings.showLyricsOnDesktop = false
            controller.sync()
            expect(
                "the stage hides when the desktop setting is off",
                !controller.isVisible
            )
            settings.showLyricsOnDesktop = true
            controller.sync()
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))

            // The settings sink hops one run loop turn before applying.
            settings.lyricsDesktop = .follow
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            expect(
                "follow reaches the lyrics stage",
                controller.collectionBehavior.contains(.moveToActiveSpace),
                "\(controller.collectionBehavior)"
            )
            settings.lyricsDesktop = .desktop
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            expect(
                "a picked desktop reaches the lyrics stage",
                !controller.collectionBehavior.contains(.canJoinAllSpaces)
                    && !controller.collectionBehavior.contains(.moveToActiveSpace),
                "\(controller.collectionBehavior)"
            )
            settings.lyricsDesktop = .all
            // The join into every desktop is checked again a moment later,
            // so wait for that before counting the stages.
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            expect(
                "all reaches the lyrics stage",
                controller.collectionBehavior.contains(.canJoinAllSpaces),
                "\(controller.collectionBehavior)"
            )

            // A window that joins every Space covers the desktops of one
            // display only, so each screen needs its own stage panel.
            let screens = NSScreen.screens
            func fills(_ rect: NSRect, _ screen: NSScreen) -> Bool {
                abs(rect.minX - screen.frame.minX) < 1
                    && abs(rect.minY - screen.frame.minY) < 1
                    && abs(rect.width - screen.frame.width) < 1
                    && abs(rect.height - screen.frame.height) < 1
            }
            let stages = controller.panelsForChecks
            expect(
                "all desktops puts a stage on every screen",
                stages.count == screens.count
                    && screens.allSatisfy { screen in
                        stages.contains { $0.isVisible && fills($0.frame, screen) }
                    }
                    && stages.allSatisfy {
                        $0.collectionBehavior.contains(.canJoinAllSpaces)
                    },
                "\(stages.count) stages for \(screens.count) screens, "
                    + "frames \(stages.map(\.frame))"
            )

            // Hiding the lyrics closes the extra stages as well; showing
            // them again puts a stage back on every screen.
            settings.showLyricsOnDesktop = false
            controller.sync()
            expect(
                "hiding all desktops closes the extra stages",
                !controller.isVisible && controller.panelsForChecks.count == 1,
                "\(controller.panelsForChecks.count) stages"
            )
            settings.showLyricsOnDesktop = true
            controller.sync()
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            expect(
                "showing all desktops again fills every screen",
                controller.panelsForChecks.count == screens.count
                    && controller.panelsForChecks.allSatisfy(\.isVisible),
                "\(controller.panelsForChecks.count) stages for \(screens.count) screens"
            )

            guard let displays = Spaces.displays() else {
                print("desktops: SkyLight did not answer")
                return
            }
            let builtIn = displays[0].desktops
            expect("at least one desktop", builtIn.count >= 1, "\(builtIn.count)")
            if let current = builtIn.current {
                expect(
                    "current desktop in range",
                    (1...builtIn.count).contains(current),
                    "\(current) of \(builtIn.count)"
                )
                print("desktop \(current) of \(builtIn.count)")
            } else {
                print("desktops: a full-screen app is showing")
            }

            // Follow reads the display SkyLight names as active, not only the
            // island's display: with the second display active, its showing
            // desktop is the one to follow, and a full-screen app there has
            // no counted desktop to follow.
            let firstDisplay = Spaces.Display(
                id: "first", name: "First", screen: nil,
                desktops: Spaces.Desktops(ids: [10, 11, 12], current: 2)
            )
            let secondDisplay = Spaces.Display(
                id: "second", name: "Second", screen: nil,
                desktops: Spaces.Desktops(ids: [20, 21], current: 1)
            )
            let fullDisplay = Spaces.Display(
                id: "full", name: "Full", screen: nil,
                desktops: Spaces.Desktops(ids: [30], current: nil)
            )
            let made = [firstDisplay, secondDisplay]
            expect(
                "follow reads the active display's desktop",
                Spaces.showingSpace(activeID: "first", displays: made) == 11
                    && Spaces.showingSpace(activeID: "second", displays: made) == 20
                    && Spaces.showingSpace(activeID: "gone", displays: made) == nil
                    && Spaces.showingSpace(activeID: nil, displays: made) == nil
                    && Spaces.showingSpace(activeID: "full", displays: [fullDisplay]) == nil,
                "first \(String(describing: Spaces.showingSpace(activeID: "first", displays: made))), "
                    + "second \(String(describing: Spaces.showingSpace(activeID: "second", displays: made)))"
            )

            // The picker is only real if SkyLight puts the stage on the desktop
            // it names, and Follow has to bring it to the showing desktop of
            // the active display, on any screen.
            if let pinDisplay = displays.first(where: {
                $0.desktops.count > 1 && $0.desktops.current != nil
            }), let current = pinDisplay.desktops.current {
                let desktops = pinDisplay.desktops
                let target = current == desktops.count ? 1 : desktops.count
                settings.pinnedSpace = desktops.ids[target - 1]
                settings.lyricsDesktop = .desktop
                // The Space switch is animated, so the check waits for it
                // rather than for a fixed moment.
                let landed = waitForSpaces([desktops.ids[target - 1]]) {
                    Spaces.spaces(of: controller.windowNumber)
                }
                expect(
                    "a picked desktop takes the lyrics stage",
                    landed == [desktops.ids[target - 1]],
                    "on \(landed), wanted \(desktops.ids[target - 1])"
                )
                expect(
                    "leaving all desktops closes the extra stages",
                    controller.panelsForChecks.count == 1,
                    "\(controller.panelsForChecks.count) stages"
                )

                settings.lyricsDesktop = .follow
                // A full-screen app on the active display has no counted
                // desktop, so there is nothing for Follow to land on then.
                if Spaces.currentSpace() != nil {
                    @MainActor func onActiveDesktop() -> Bool {
                        guard let active = Spaces.currentSpace() else { return false }
                        return Spaces.spaces(of: controller.windowNumber) == [active]
                    }
                    let deadline = Date().addingTimeInterval(4)
                    while !onActiveDesktop() && Date() < deadline {
                        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
                    }
                    expect(
                        "follow brings the stage to the active display's showing desktop",
                        onActiveDesktop(),
                        "on \(Spaces.spaces(of: controller.windowNumber)), "
                            + "active \(String(describing: Spaces.currentSpace()))"
                    )
                    if let active = Spaces.currentSpace(),
                       let found = Spaces.desktop(of: active),
                       let screen = found.display.screen {
                        print("follow desktop \(found.number) of \(found.display.desktops.count) on \(found.display.name)")
                        let frame = controller.panelsForChecks.first?.frame
                        expect(
                            "follow fills the active display's screen",
                            frame.map { fills($0, screen) } == true,
                            "screen \(screen.frame), stage \(String(describing: frame))"
                        )
                    }
                } else {
                    print("follow: a full-screen app is showing")
                }
            }

            // A pick on the other display has to land on that display's
            // desktop and fill its screen, not stay on the island's display.
            // No display but the built-in one means there is nothing to check.
            if let other = displays.dropFirst().first,
               let screen = other.screen,
               let space = other.desktops.showingSpace ?? other.desktops.ids.first {
                settings.pinnedSpace = space
                settings.lyricsDesktop = .desktop
                let landed = waitForSpaces([space]) {
                    Spaces.spaces(of: controller.windowNumber)
                }
                let frame = controller.panelsForChecks.first?.frame
                expect(
                    "a pick on another display fills that screen",
                    landed == [space] && frame.map { fills($0, screen) } == true,
                    "landed \(landed), wanted [\(space)], "
                        + "screen \(screen.frame), stage \(String(describing: frame))"
                )
            }

            // And back to every desktop.
            settings.lyricsDesktop = .all
            RunLoop.main.run(until: Date().addingTimeInterval(1.5))
            expect(
                "all desktops hands the stage back",
                controller.collectionBehavior.contains(.canJoinAllSpaces),
                "\(controller.collectionBehavior)"
            )
        }
    }

    private static func checkLyrics() {
        let lrc = """
        [ar:Test]
        [00:01.20]first line
        [00:03.50]second line
        [00:06.00]third line
        [00:06.00]third line again
        """
        let lines = LRC.parse(lrc)
        expect("lrc line count", lines.count == 4, "got \(lines.count)")
        expect("lrc first timestamp", lines.first.map { abs($0.start - 1.2) < 0.001 } ?? false)

        let frame = LyricTiming.frame(at: 4.0, lines: lines)
        expect("frame index", frame.index == 1, "got \(frame.index)")
        expect("frame words", frame.words == ["second", "line"], "got \(frame.words)")
        expect("frame progress", abs(frame.progress - 0.2) < 0.01, "got \(frame.progress)")

        let end = LyricTiming.frame(at: 9.0, lines: lines)
        expect("last line active", end.index == lines.count - 1, "got \(end.index)")

        // `[offset:±n]` is in milliseconds, and a positive value shows every
        // line sooner; no stamp may go below zero.
        let sooner = LRC.parse("[offset:+500]\n[00:01.00]early\n[00:02.00]later")
        expect(
            "lrc offset shows the lines sooner",
            sooner.first.map { abs($0.start - 0.5) < 0.001 } ?? false,
            "got \(sooner.first?.start ?? -1)"
        )
        expect(
            "lrc offset never goes below zero",
            LRC.parse("[offset:+500]\n[00:00.20]first").first.map { $0.start == 0 } ?? false
        )
        expect(
            "a negative lrc offset shows the lines later",
            LRC.parse("[00:01.00]late\n[offset:-250]").first.map { abs($0.start - 1.25) < 0.001 } ?? false
        )

        // Enhanced LRC times every word itself: the sung word changes when
        // the file says it does, not when the characters would guess it.
        let enhanced = LRC.parse("[00:10.00]<00:10.00>hello <00:11.50>world")
        expect("enhanced lrc strips the word tags", enhanced.first?.text == "hello world")
        expect(
            "enhanced lrc keeps the word stamps",
            enhanced.first?.cues.map { $0.count == 2 && abs($0[1] - 11.5) < 0.001 } ?? false
        )
        let opening = LyricTiming.frame(at: 10.2, lines: enhanced)
        expect(
            "enhanced lrc starts on the first word",
            opening.words == ["hello", "world"] && opening.activeWord == 0,
            "got \(opening.words) at \(opening.activeWord)"
        )
        expect(
            "enhanced lrc reveals only the first word at its stamp",
            opening.revealedWords == 1,
            "got \(opening.revealedWords)"
        )
        let later = LyricTiming.frame(at: 11.6, lines: enhanced)
        expect(
            "enhanced lrc moves on the stamp",
            later.activeWord == 1 && later.revealedWords == 2,
            "active \(later.activeWord), revealed \(later.revealedWords)"
        )
        expect(
            "a word-only line is timed from its first word",
            LRC.parse("<00:05.00>only line").first.map { abs($0.start - 5) < 0.001 } ?? false
        )

        // Plain LRC has no word stamps, so the syllable estimate owns both the
        // active word and the part of the line revealed around it.
        let plain = LRC.parse("[00:00.00]one two three four\n[00:08.00]next")
        let early = LyricTiming.frame(at: 0.1, lines: plain)
        let middlePlain = LyricTiming.frame(at: 1.5, lines: plain)
        let endedPlain = LyricTiming.frame(at: 2.5, lines: plain)
        expect(
            "plain lrc reveals the first word on its start",
            early.revealedWords == 1,
            "got \(early.revealedWords)"
        )
        expect(
            "plain lrc reveals the line as it is sung",
            middlePlain.revealedWords == 3 && middlePlain.revealedWords > early.revealedWords,
            "got \(middlePlain.revealedWords)"
        )
        expect(
            "plain lrc finishes a short line before a long gap",
            endedPlain.revealedWords == 4,
            "got \(endedPlain.revealedWords) at 2.5s before the next stamp at 8s"
        )

        // A search answers with every version of the song: the timed hit has
        // to be the one whose running time is the track's.
        let hits = [
            LyricsService.LRCPayload(syncedLyrics: "[00:01.00]live", duration: 240),
            LyricsService.LRCPayload(syncedLyrics: "[00:01.00]studio", duration: 181),
            LyricsService.LRCPayload(syncedLyrics: nil, duration: 181)
        ]
        expect(
            "the closest timed hit wins",
            LyricsService.closest(of: hits, duration: 181)?.syncedLyrics == "[00:01.00]studio"
        )
        expect(
            "a hit without timings never wins",
            LyricsService.closest(of: [hits[2]], duration: 181) == nil
        )

        // A word-stamped cut within two seconds of the closest line-timed cut
        // knows every word itself, so its cues win over an estimate.
        let worded = LyricsService.LRCPayload(
            syncedLyrics: "[00:01.00]<00:01.00>hello <00:02.00>world",
            duration: 183
        )
        expect(
            "a close word-stamped hit wins over line timing",
            LyricsService.closest(of: [hits[1], worded], duration: 181)?.duration == 183
        )
        let distantWorded = LyricsService.LRCPayload(
            syncedLyrics: "[00:01.00]<00:01.00>hello <00:02.00>world",
            duration: 190
        )
        expect(
            "a distant word-stamped cut does not win",
            LyricsService.closest(of: [hits[1], distantWorded], duration: 181)?.duration == 181
        )

        // A cached set from another cut runs past the end of this track; it
        // is not reused, and the new fetch replaces it.
        expect(
            "a cached set fits the track",
            LyricsService.fits([LyricLine(start: 180, text: "last")], duration: 181)
        )
        expect(
            "another cut's cached words are not reused",
            !LyricsService.fits([LyricLine(start: 235, text: "outro")], duration: 181)
        )
        // A long instrumental outro is not a wrong cut: the words still end
        // before the track, so they are kept rather than re-fetched forever.
        expect(
            "a long outro still fits the track",
            LyricsService.fits([LyricLine(start: 140, text: "outro")], duration: 209)
        )
        expect(
            "fourteen lyric styles",
            LyricsStyle.allCases.map(\.title)
                == ["Lines", "Big Words", "Lens", "Crawl", "Stars", "Beacon", "Collage", "Flowers", "Neon Title", "Clouds", "Arcade", "Terminal", "Newspaper Match Cut", "Native Apps"]
        )
        expect(
            "the native style stacks the line as bubbles and a now playing card",
            LyricsStyle(rawValue: "native") == .native
                && LyricsStyle.native.subtitle == "The line as chat bubbles, a note, and a now playing card."
                && !LyricsStyle.native.usesWordColor
        )
        expect(
            "the newspaper style cuts the line onto fresh pages",
            LyricsStyle(rawValue: "newspaper") == .newspaper
                && LyricsStyle.newspaper.subtitle == "The line cut into headlines on fresh newspaper pages."
                && !LyricsStyle.newspaper.usesWordColor
        )
        expect(
            "the terminal style types the line as code",
            LyricsStyle.terminal.subtitle == "The line typed out as code."
        )
        expect(
            "terminal offers five code languages",
            TerminalLanguage.allCases.map(\.title) == ["Python", "Java", "C++", "Ruby", "Swift"]
        )
        expect(
            "every terminal language types the line",
            TerminalLanguage.allCases.allSatisfy {
                LyricsRenderer.terminalCode(["hello", "world"], language: $0)
                    .contains("hello world")
            }
        )
        expect(
            "python prints the line",
            LyricsRenderer.terminalCode(["hello", "world"], language: .python)
                == "print(\"hello world\")"
        )
        expect(
            "java prints the line",
            LyricsRenderer.terminalCode(["hello", "world"], language: .java)
                == "System.out.println(\"hello world\");"
        )
        expect(
            "c++ prints the line",
            LyricsRenderer.terminalCode(["hello", "world"], language: .cpp)
                == "std::cout << \"hello world\" << std::endl;"
        )
        expect(
            "ruby puts the line",
            LyricsRenderer.terminalCode(["hello", "world"], language: .ruby)
                == "puts \"hello world\""
        )
        expect(
            "swift prints the line",
            LyricsRenderer.terminalCode(["hello", "world"], language: .swift)
                == "print(\"hello world\")"
        )
        expect(
            "terminal escapes a quote in the lyric",
            LyricsRenderer.terminalCode(["say \"hi\""], language: .python)
                == "print(\"say \\\"hi\\\"\")"
        )
        expect(
            "the terminal keeps its own syntax colours",
            !LyricsStyle.terminal.usesWordColor
        )
        expect(
            "the stored terminal language still selects C++",
            TerminalLanguage(rawValue: "cpp") == .cpp
        )
        expect(
            "every lyric style describes itself",
            LyricsStyle.allCases.allSatisfy { !$0.subtitle.isEmpty }
        )
        expect(
            "the stars style draws constellations",
            LyricsStyle.stars.subtitle == "Lyrics drawn as constellations."
        )
        expect(
            "the beacon is its own style",
            LyricsStyle.beacon.subtitle == "One word glowing at a time."
        )
        expect(
            "the neon title lights the whole line",
            LyricsStyle.neonTitle.subtitle == "The line lights up like a neon sign."
        )
        expect(
            "the arcade style keeps its pixel letters on a cabinet screen",
            LyricsStyle.arcade.subtitle == "Pixel letters on a neon arcade screen."
        )
        expect(
            "the stored clouds setting still selects Clouds",
            LyricsStyle(rawValue: "clouds") == .clouds
        )
        expect(
            "the clouds style floats the line in soft cloud letters",
            LyricsStyle.clouds.subtitle == "The line floats in soft cloud letters."
        )
        expect(
            "the crawl style recedes into space",
            LyricsStyle.crawl.subtitle == "The line recedes into deep space."
        )
        expect(
            "the flowers style grows the line as it is sung",
            LyricsStyle.flowers.subtitle == "The line grows into a garden."
                && abs(Flowers.growth(index: 0, active: 2, progress: 0.5) - 1) < 1e-9
                && abs(Flowers.growth(index: 2, active: 2, progress: 0) - 0.35) < 1e-9
                && abs(Flowers.growth(index: 2, active: 2, progress: 1) - 1) < 1e-9
                && abs(Flowers.growth(index: 3, active: 2, progress: 1) - 0.55) < 1e-9
        )
    }

    /// Fetched lyrics stay on disk, so a song played again loads from the
    /// cache instead of asking the services every time. A song with no lyrics
    /// is remembered too, for a week.
    private static func checkLyricsCache() {
        MainActor.assumeIsolated {
            let empty = URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("np-no-lyrics-\(UUID().uuidString)", isDirectory: true)
            let track = Track(
                source: .spotify,
                title: "Cache Check \(UUID().uuidString)",
                artist: "Checker",
                album: "",
                duration: 180,
                position: 0,
                isPlaying: true,
                artwork: nil,
                filePath: nil
            )
            let missingTrack = Track(
                source: .spotify,
                title: "Cache Check None \(UUID().uuidString)",
                artist: "Checker",
                album: "",
                duration: 180,
                position: 0,
                isPlaying: true,
                artwork: nil,
                filePath: nil
            )
            let key = LyricsService.cacheKey(for: track)
            let missingKey = LyricsService.cacheKey(for: missingTrack)
            let oldMark = LyricsCache.url(for: missingKey)
                .deletingLastPathComponent()
                .appendingPathComponent(LyricsCache.hash("2\u{1}" + missingKey) + ".missing")
            defer {
                try? FileManager.default.removeItem(at: LyricsCache.url(for: key))
                try? FileManager.default.removeItem(at: LyricsCache.url(for: missingKey))
                try? FileManager.default.removeItem(at: oldMark)
            }

            let lines = [
                LyricLine(start: 1, text: "first line"),
                LyricLine(start: 2.5, text: "second line", cues: [2.5, 3.0])
            ]
            LyricsCache.write(lines, for: key)
            expect(
                "saved lyrics read back whole",
                LyricsCache.read(key) == lines,
                "got \(String(describing: LyricsCache.read(key)))"
            )
            expect("a lyric file is not marked missing", !LyricsCache.isMissing(key))

            func wait(_ ready: () -> Bool) -> Bool {
                let deadline = Date().addingTimeInterval(3)
                while !ready() && Date() < deadline {
                    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                }
                return ready()
            }

            // A repeat play reads the saved words without calling the network.
            let service = LyricsService()
            var done = false
            Task { @MainActor in
                await service.load(for: track, folder: empty.path)
                done = true
            }
            let cachedDone = wait { done }
            expect(
                "a repeat play loads lyrics from the cache",
                cachedDone && service.source == .cache && service.lines == lines,
                "done \(cachedDone) source \(String(describing: service.source))"
            )

            // A song with no lyrics is not looked up again on the next play.
            LyricsCache.writeMissing(for: missingKey)
            expect("a no-lyrics result is saved", LyricsCache.isMissing(missingKey))
            let missingService = LyricsService()
            done = false
            let started = Date()
            Task { @MainActor in
                await missingService.load(for: missingTrack, folder: empty.path)
                done = true
            }
            let missingDone = wait { done }
            expect(
                "a repeat play with no lyrics skips the lookup",
                missingDone && missingService.missing
                    && missingService.status == "No lyrics for this track"
                    && Date().timeIntervalSince(started) < 2.5,
                "done \(missingDone) status \(missingService.status)"
            )

            // The mark runs out after a week, so new lyrics get found later.
            LyricsCache.writeMissing(
                for: missingKey,
                now: Date().addingTimeInterval(-LyricsCache.missingLifetime - 60)
            )
            expect("an old no-lyrics mark runs out", !LyricsCache.isMissing(missingKey))

            // A mark from a build before Kugou existed has an older name: it
            // is ignored and swept from the folder, so the song is looked up
            // again.
            try? Data().write(to: oldMark)
            expect("a mark from an older build is ignored", !LyricsCache.isMissing(missingKey))
            LyricsCache.sweepOldMarks()
            expect(
                "an older mark is removed from the cache",
                !FileManager.default.fileExists(atPath: oldMark.path)
            )
            LyricsCache.writeMissing(for: missingKey)
            LyricsCache.sweepOldMarks()
            expect("a current no-lyrics mark survives the sweep", LyricsCache.isMissing(missingKey))

            // New words clear the mark, and the mark drops older words.
            LyricsCache.writeMissing(for: missingKey)
            LyricsCache.write(lines, for: missingKey)
            expect("new lyrics clear the no-lyrics mark", !LyricsCache.isMissing(missingKey))
            LyricsCache.writeMissing(for: missingKey)
            expect("a no-lyrics mark drops old words", LyricsCache.read(missingKey) == nil)
            LyricsCache.clearMissing(for: missingKey)
            expect("the no-lyrics mark can be cleared", !LyricsCache.isMissing(missingKey))
        }
    }

    /// The Flowers backgrounds: Type Garden's ten papers are all offered, and
    /// the cover match picks the paper whose paper and rose both appear on the
    /// sleeve. The other styles keep the lyric theme's black or white.
    private static func checkFlowersPalettes() {
        expect(
            "the flowers style offers ten garden papers",
            FlowersBackdrop.gardens.count == 10,
            "got \(FlowersBackdrop.gardens.count)"
        )
        expect(
            "the flowers style offers a cover match",
            FlowersBackdrop.allCases.contains(.album)
        )
        expect(
            "every flowers background has its own name",
            Set(FlowersBackdrop.allCases.map(\.title)).count == FlowersBackdrop.allCases.count
        )
        expect(
            "the ten papers come before the cover match",
            FlowersBackdrop.allCases == FlowersBackdrop.gardens + [.album]
        )

        let palettes: [(name: String, choice: FlowersBackdrop, palette: FlowersPalette)] = [
            ("Rose Noir", .noir, .noir),
            ("Paper", .paper, .paper),
            ("Midnight", .midnight, .midnight),
            ("Olive", .olive, .olive),
            ("Orchid", .orchid, .orchid),
            ("Forest", .forest, .forest),
            ("Scarlet", .scarlet, .scarlet),
            ("Wheat", .wheat, .wheat),
            ("Blush", .blush, .blush),
            ("Graphite", .graphite, .graphite)
        ]
        for entry in palettes {
            let cover = [entry.palette.background, entry.palette.rose]
            let picked = FlowersPalette.matchedChoice(for: cover)
            expect(
                "the \(entry.name) cover matches its own paper",
                picked == entry.choice,
                "got \(picked.title)"
            )
        }
        expect(
            "a coverless track falls back to Rose Noir",
            FlowersPalette.matchedChoice(for: []) == .noir
        )
        expect(
            "a fixed paper names itself",
            FlowersBackdrop.paper.caption(cover: []) == "Paper"
        )
        expect(
            "the cover match names the paper it picked",
            FlowersBackdrop.album.caption(
                cover: [FlowersPalette.paper.background, FlowersPalette.paper.rose]
            ) == "Matched to the album cover · Paper"
        )

        MainActor.assumeIsolated {
            // A real sleeve goes through the same sampler the collage uses;
            // a navy field with a coral print has to land on Midnight.
            if let image = syntheticCover(), let papers = AlbumPalette.palette(from: image) {
                let picked = FlowersPalette.matchedChoice(
                    for: papers.map { Color(nsColor: $0) }
                )
                expect(
                    "a navy sleeve with a coral print takes Midnight",
                    picked == .midnight,
                    "got \(picked.title)"
                )
            } else {
                fail("a synthetic sleeve has no palette")
            }

            // No artwork is not the sample papers: there is nothing to match,
            // so the garden stays Rose Noir rather than claiming a cover.
            let noCover = Track(
                source: .music, title: "No Cover", artist: "", album: "",
                duration: 100, position: 0, isPlaying: false, artwork: nil, filePath: nil
            )
            let colors = AlbumPalette.colors(for: noCover, theme: .black)
            expect("a track without artwork has no cover colours", colors.cover.isEmpty)
            let fallback = LyricsLook(
                style: .flowers,
                theme: .black,
                backdrop: .album,
                track: noCover
            )
            expect(
                "the cover match falls back to Rose Noir without a sleeve",
                fallback.flatBackground == FlowersPalette.noir.background
            )

            // A solid sleeve has too little colour for the collage sampler,
            // but it is still artwork and still has a colour to match.
            let solid = Track(
                source: .music, title: "Solid Black Sleeve", artist: "", album: "",
                duration: 100, position: 0, isPlaying: false,
                artwork: solidCover(.black), filePath: nil
            )
            expect(
                "a solid sleeve still has a cover colour",
                !AlbumPalette.colors(for: solid, theme: .black).cover.isEmpty
            )
            let solidLook = LyricsLook(
                style: .flowers,
                theme: .black,
                backdrop: .album,
                track: solid
            )
            expect(
                "a solid black sleeve matches Rose Noir",
                solidLook.flatBackground == FlowersPalette.noir.background
            )

            let lines = LyricsLook(
                style: .lines,
                theme: .white,
                backdrop: .midnight,
                track: nil
            )
            expect(
                "the other styles keep the lyric theme",
                lines.flowers == nil && lines.flatBackground == LyricsTheme.white.background
            )
            let flowers = LyricsLook(
                style: .flowers,
                theme: .white,
                backdrop: .midnight,
                track: nil
            )
            expect(
                "flowers paints its own paper and ink",
                flowers.flatBackground == FlowersPalette.midnight.background
                    && flowers.ink == FlowersPalette.midnight.ink,
                "got \(flowers.flowers?.background.description ?? "nil")"
            )
        }
    }

    /// The crawl's perspective: each line behind the sung one sits higher and
    /// smaller, and the progression from the end of one line to the start of
    /// the next is continuous rather than snapping back down.
    private static func checkCrawl() {
        let card = CGSize(width: 404, height: 184)
        let near = LyricsRenderer.crawlProjection(distance: 0, progress: 0, size: card)
        let far = LyricsRenderer.crawlProjection(distance: 3, progress: 0.5, size: card)
        expect(
            "crawl: far lines sit higher and smaller",
            far.y < near.y && far.scale < near.scale && far.scale > 0
        )
        expect(
            "crawl: the sung line starts on the card",
            near.y > 0 && near.y < card.height && near.scale > 0.5,
            "\(near)"
        )

        let end = LyricsRenderer.crawlProjection(distance: 0, progress: 1, size: card)
        let next = LyricsRenderer.crawlProjection(distance: 1, progress: 0, size: card)
        expect(
            "crawl: the scroll continues across a line change",
            abs(end.y - next.y) < 0.001 && abs(end.scale - next.scale) < 0.001,
            "end \(end) next \(next)"
        )

        let stage = CGSize(width: 1512, height: 982)
        let stageNear = LyricsRenderer.crawlProjection(distance: 0, progress: 0, size: stage)
        let stageFar = LyricsRenderer.crawlProjection(distance: 8, progress: 0, size: stage)
        expect(
            "crawl: the full-screen crawl uses the stage's height",
            stageFar.y < stageNear.y && stageFar.scale < stageNear.scale,
            "near \(stageNear) far \(stageFar)"
        )
        // The card keeps at most seven visual rows and the stage at most
        // thirteen; every one of those has to stay on the slide.
        let cardRows = (0..<7).map {
            LyricsRenderer.crawlProjection(distance: $0, progress: 0, size: card)
        }
        let stageRows = (0..<13).map {
            LyricsRenderer.crawlProjection(distance: $0, progress: 0, size: stage)
        }
        expect(
            "crawl: every card row stays on the slide",
            cardRows.allSatisfy { $0.y > 0 && $0.y < card.height && $0.scale > 0.2 },
            "\(cardRows.map(\.y))"
        )
        expect(
            "crawl: every stage row stays on the slide",
            stageRows.allSatisfy { $0.y > 0 && $0.y < stage.height && $0.scale > 0.2 },
            "\(stageRows.map(\.y))"
        )
        // A typical nine-line stage block should read around the middle of the
        // screen rather than hanging at the bottom edge.
        let stageBlockCentre = (stageNear.y + stageFar.y) / 2 / stage.height
        expect(
            "crawl: the stage block sits around the middle",
            abs(stageBlockCentre - 0.5) < 0.06,
            "centre \(stageBlockCentre)"
        )
        // The card carries a header over the top of its canvas. Its seven-row
        // extreme still has to start below that header and read around the
        // middle rather than at the bottom edge.
        let cardBlockCentre = (cardRows[0].y + cardRows[6].y) / 2 / card.height
        expect(
            "crawl: the card block sits around the middle",
            abs(cardBlockCentre - 0.5) < 0.08,
            "centre \(cardBlockCentre)"
        )
        expect(
            "crawl: the card block clears its header",
            cardRows[6].y > card.height * 0.16,
            "top row \(cardRows[6].y)"
        )

        // A current line with more words than usual must give up type size
        // rather than overflow the row budget or push its oldest words into
        // the fade.
        let longLine = LyricLine(
            start: 0,
            text: Array(repeating: "hold the light under the notch", count: 6)
                .joined(separator: " ")
        )
        let cardCounts = LyricsRenderer.crawlRowCounts(at: 0, lines: [longLine], size: card)
        let stageCounts = LyricsRenderer.crawlRowCounts(at: 0, lines: [longLine], size: stage)
        expect(
            "crawl: a long current line fits the card row budget",
            !cardCounts.isEmpty && cardCounts.reduce(0, +) <= 7,
            "\(cardCounts)"
        )
        expect(
            "crawl: a long current line fits the stage row budget",
            !stageCounts.isEmpty && stageCounts.reduce(0, +) <= 13,
            "\(stageCounts)"
        )
    }

    /// The word-colour choice: Default must be the theme's own ink, Album must
    /// use the cover's sampled accent, and the presets must stay distinct on
    /// the two lyric themes.
    private static func checkLyricAccent() {
        expect(
            "word color offers default, album and seven presets",
            LyricAccent.allCases.count == 9,
            "got \(LyricAccent.allCases.count)"
        )
        expect(
            "every word color has its own name",
            Set(LyricAccent.allCases.map(\.title)).count == LyricAccent.allCases.count
        )
        expect(
            "word color belongs to Lines, Stars, Beacon, Neon Title, Clouds and Arcade",
            LyricsStyle.allCases.filter { $0.usesWordColor }
                == [.lines, .stars, .beacon, .neonTitle, .clouds, .arcade]
        )
        expect(
            "the word-color presets include red, green and blue",
            [.red, .green, .blue].allSatisfy(LyricAccent.allCases.contains)
        )

        MainActor.assumeIsolated {
            let blackDefault = LyricsLook(
                style: .lines,
                theme: .black,
                backdrop: .noir,
                track: nil,
                accent: .theme
            )
            expect(
                "the default word color is white on black",
                blackDefault.colors.accent == LyricsTheme.black.foreground
            )

            let whiteDefault = LyricsLook(
                style: .stars,
                theme: .white,
                backdrop: .paper,
                track: nil,
                accent: .theme
            )
            expect(
                "the default word color is black on white",
                whiteDefault.colors.accent == LyricsTheme.white.foreground
            )

            let neon = LyricsLook(
                style: .neonTitle,
                theme: .white,
                backdrop: .paper,
                track: nil,
                accent: .theme
            )
            let sampledWhite = AlbumPalette.colors(for: nil, theme: .white).accent
            let neonDefault = LyricAccent.theme.resolved(
                style: .neonTitle,
                theme: .white,
                album: sampledWhite
            )
            expect(
                "Neon Title has its own default color",
                neon.colors.accent == neonDefault && neonDefault != sampledWhite
            )

            let cloud = LyricsLook(
                style: .clouds,
                theme: .white,
                backdrop: .paper,
                track: nil,
                accent: .theme
            )
            let cloudDefault = LyricAccent.theme.resolved(
                style: .clouds,
                theme: .white,
                album: sampledWhite
            )
            expect(
                "Clouds has its own default color",
                cloud.colors.accent == cloudDefault && cloudDefault != sampledWhite
            )

            let album = LyricsLook(
                style: .beacon,
                theme: .black,
                backdrop: .noir,
                track: nil,
                accent: .album
            )
            let sampled = AlbumPalette.colors(for: nil, theme: .black).accent
            expect(
                "the album word color uses the sampled cover accent",
                album.colors.accent == sampled
            )

            let redOnBlack = LyricAccent.red.resolved(
                theme: .black,
                album: blackDefault.colors.accent
            )
            let redOnWhite = LyricAccent.red.resolved(
                theme: .white,
                album: whiteDefault.colors.accent
            )
            expect(
                "a fixed word color changes for the lyric theme",
                redOnBlack != redOnWhite
            )
            expect(
                "a fixed word color is not the default ink",
                redOnBlack != blackDefault.colors.accent
                    && redOnWhite != whiteDefault.colors.accent
            )

            let redLook = LyricsLook(
                style: .lines,
                theme: .black,
                backdrop: .noir,
                track: nil,
                accent: .red
            )
            expect(
                "the selected preset reaches the renderer's accent",
                redLook.colors.accent == redOnBlack
            )
        }
    }

    /// A navy sleeve with a coral print and a white title bar, drawn small so
    /// the same colour sampler the app uses has real pixels to read.
    private static func syntheticCover() -> NSImage? {
        NSImage(size: NSSize(width: 200, height: 200), flipped: false) { rect in
            NSColor(srgbRed: 16.0 / 255, green: 28.0 / 255, blue: 66.0 / 255, alpha: 1).setFill()
            rect.fill()
            NSColor(srgbRed: 178.0 / 255, green: 75.0 / 255, blue: 80.0 / 255, alpha: 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: 45, y: 45, width: 110, height: 110)).fill()
            NSColor.white.setFill()
            NSRect(x: 28, y: 172, width: 144, height: 10).fill()
            return true
        }
    }

    /// A single-colour sleeve, for the artwork that has no palette of its own.
    private static func solidCover(_ color: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 200, height: 200), flipped: false) { rect in
            color.setFill()
            rect.fill()
            return true
        }
    }

    /// The fallback source: its search and lyric payloads, the match that picks
    /// the studio cut, and the credit lines that are not lyrics.
    private static func checkNetEase() {
        let search = """
        {"result":{"songs":[
            {"id":1,"name":"Sucker","duration":181026,"artists":[{"name":"Jonas Brothers"}]},
            {"id":2,"name":"Sucker (Live)","duration":193173,"artists":[{"name":"Jonas Brothers"}]},
            {"id":3,"name":"Sucker","duration":195200,"artists":[{"name":"Cover Band"}]}
        ]}}
        """
        let songs = NetEase.songs(from: Data(search.utf8))
        expect("netease reads the search", songs.count == 3, "got \(songs.count)")
        expect(
            "netease reads the duration",
            songs.first.map { abs($0.duration - 181.026) < 0.01 } ?? false
        )

        let best = NetEase.best(of: songs, title: "Sucker", artist: "Jonas Brothers", duration: 181)
        expect("netease picks the studio cut", best?.id == 1, "got \(best?.id ?? -1)")
        let live = NetEase.best(of: songs, title: "Sucker (Live)", artist: "Jonas Brothers", duration: 193)
        expect("netease picks the live cut", live?.id == 2, "got \(live?.id ?? -1)")
        expect(
            "netease ignores another song",
            NetEase.best(of: songs, title: "Sugar", artist: "Jonas Brothers", duration: 181) == nil
        )

        let payload = """
        {"lrc":{"lyric":"[00:00.000] 作词 : Ryan Tedder\\n[00:00.115] 作曲 : Ryan Tedder\\n[00:00.231]We go together\\n[00:02.529]Better than birds of a feather\\n[00:06.579]"}}
        """
        // A tag or a version suffix names one song; another title does not.
        let versions = NetEase.songs(from: Data("""
        {"result":{"songs":[
            {"id":4,"name":"Sucker (feat. Somebody)","duration":181026,"artists":[{"name":"Jonas Brothers"}]},
            {"id":5,"name":"Sucker Punch","duration":181026,"artists":[{"name":"Jonas Brothers"}]},
            {"id":6,"name":"Sucker - Remastered","duration":181026,"artists":[{"name":"Jonas Brothers"}]},
            {"id":7,"name":"Sucker","duration":181026,"artists":[{"name":"Jonas Brothers"}]},
            {"id":8,"name":"Sucker","duration":181026,"artists":[{"name":"Jonas Brothers"}]}
        ]}}
        """.utf8))
        let feat = NetEase.best(of: versions, title: "Sucker", artist: "Jonas Brothers", duration: 181)
        expect("netease matches a feat version", feat?.id == 7, "got \(feat?.id ?? -1)")
        let tie = NetEase.best(of: [versions[3], versions[4]], title: "Sucker", artist: "Jonas Brothers", duration: 181)
        expect("netease keeps the first on a tie", tie?.id == 7, "got \(tie?.id ?? -1)")
        let punch = NetEase.best(of: [versions[1]], title: "Sucker", artist: "Jonas Brothers", duration: 181)
        expect("netease refuses another song", punch == nil, "got \(punch?.id ?? -1)")
        let remaster = NetEase.best(of: [versions[2]], title: "Sucker", artist: "Jonas Brothers", duration: 181)
        expect("netease matches a remaster", remaster?.id == 6, "got \(remaster?.id ?? -1)")

        expect("netease ignores bad json", NetEase.songs(from: Data("{".utf8)).isEmpty)
        expect("netease ignores a null result", NetEase.songs(from: Data(#"{"result":null}"#.utf8)).isEmpty)

        // Another artist's words are worse than none: a cover cannot match.
        let cover = NetEase.songs(from: Data("""
        {"result":{"songs":[
            {"id":9,"name":"Sucker","duration":181026,"artists":[{"name":"Cover Band"}]}
        ]}}
        """.utf8))
        expect(
            "netease refuses another artist",
            NetEase.best(of: cover, title: "Sucker", artist: "Jonas Brothers", duration: 181) == nil
        )

        // A live cut runs far longer than the song: the running time ranks
        // the versions, so the one that fits the track wins.
        let cuts = NetEase.songs(from: Data("""
        {"result":{"songs":[
            {"id":20,"name":"Sucker","duration":240000,"artists":[{"name":"Jonas Brothers"}]},
            {"id":21,"name":"Sucker","duration":181000,"artists":[{"name":"Jonas Brothers"}]}
        ]}}
        """.utf8))
        let fitted = NetEase.best(of: cuts, title: "Sucker", artist: "Jonas Brothers", duration: 181)
        expect("netease takes the cut that fits", fitted?.id == 21, "got \(fitted?.id ?? -1)")

        // Wide punctuation and typographic dashes are version tags too.
        let wide = NetEase.songs(from: Data("""
        {"result":{"songs":[
            {"id":10,"name":"Sucker（Live）","duration":181026,"artists":[{"name":"Jonas Brothers"}]},
            {"id":11,"name":"Sucker – Remastered","duration":181026,"artists":[{"name":"Jonas Brothers"}]},
            {"id":12,"name":"七里香（Live）","duration":181026,"artists":[{"name":"周杰伦"}]}
        ]}}
        """.utf8))
        expect(
            "netease matches wide brackets",
            NetEase.best(of: [wide[0]], title: "Sucker", artist: "Jonas Brothers", duration: 181)?.id == 10
        )
        expect(
            "netease matches a typographic dash",
            NetEase.best(of: [wide[1]], title: "Sucker", artist: "Jonas Brothers", duration: 181)?.id == 11
        )
        expect(
            "netease matches a cjk version",
            NetEase.best(of: [wide[2]], title: "七里香", artist: "周杰伦", duration: 181)?.id == 12
        )

        // A hyphen joins two words, and a traditional name is the same act.
        let joined = NetEase.songs(from: Data("""
        {"result":{"songs":[
            {"id":15,"name":"Halo","duration":261000,"artists":[{"name":"Beyoncé and Jay-Z"}]}
        ]}}
        """.utf8))
        expect(
            "netease folds hyphens",
            NetEase.best(of: joined, title: "Halo", artist: "Beyoncé & Jay Z", duration: 261)?.id == 15
        )
        let traditional = NetEase.songs(from: Data("""
        {"result":{"songs":[
            {"id":16,"name":"七里香","duration":299000,"artists":[{"name":"周杰伦"}]}
        ]}}
        """.utf8))
        expect(
            "netease folds traditional names",
            NetEase.best(of: traditional, title: "七里香", artist: "周杰倫", duration: 299)?.id == 16
        )

        // Join words and the order of the names do not change the act.
        let acts = NetEase.songs(from: Data("""
        {"result":{"songs":[
            {"id":13,"name":"The Boxer","duration":312000,"artists":[{"name":"Simon and Garfunkel"}]},
            {"id":14,"name":"Feel So Close","duration":209000,"artists":[{"name":"Dua Lipa, Calvin Harris"}]}
        ]}}
        """.utf8))
        expect(
            "netease folds join words",
            NetEase.best(of: [acts[0]], title: "The Boxer", artist: "Simon & Garfunkel", duration: 312)?.id == 13
        )
        expect(
            "netease ignores the names' order",
            NetEase.best(of: [acts[1]], title: "Feel So Close", artist: "Calvin Harris feat. Dua Lipa", duration: 209)?.id == 14
        )

        // A stage name and a full name are one act; a tribute band is not.
        let stages = NetEase.songs(from: Data("""
        {"result":{"songs":[
            {"id":15,"name":"Halo","duration":261000,"artists":[{"name":"Beyoncé"}]},
            {"id":16,"name":"Halo","duration":261000,"artists":[{"name":"Beyoncé Knowles"}]},
            {"id":17,"name":"Sucker","duration":181026,"artists":[{"name":"Jonas Brothers Tribute"}]}
        ]}}
        """.utf8))
        expect(
            "netease matches a stage name",
            NetEase.best(of: [stages[0]], title: "Halo", artist: "Beyoncé Knowles", duration: 261)?.id == 15
        )
        expect(
            "netease matches a full name",
            NetEase.best(of: [stages[1]], title: "Halo", artist: "Beyoncé", duration: 261)?.id == 16
        )
        expect(
            "netease refuses a tribute band",
            NetEase.best(of: [stages[2]], title: "Sucker", artist: "Jonas Brothers", duration: 181) == nil
        )

        // The fallback outcome: the "no lyrics" / "couldn't reach" split.
        if case .found(let fallback, let source) = LyricsService.resolve(
            netEase: .found([LyricLine(start: 1, text: "words")]),
            kugou: .none,
            lrclibFailed: true
        ) {
            expect("fallback keeps the words", fallback.count == 1 && source == .netEase)
        } else {
            fail("fallback loses the found lyrics")
        }
        if case .notFound = LyricsService.resolve(netEase: .none, kugou: .none, lrclibFailed: true) {
            expect("fallback reports no lyrics", true)
        } else {
            fail("fallback misreports an empty answer")
        }
        if case .unreachable = LyricsService.resolve(
            netEase: .unreachable,
            kugou: .unreachable,
            lrclibFailed: true
        ) {
            expect("fallback reports both unreachable", true)
        } else {
            fail("fallback misreports a double miss")
        }
        if case .notFound = LyricsService.resolve(
            netEase: .unreachable,
            kugou: .unreachable,
            lrclibFailed: false
        ) {
            expect("fallback keeps lrclib's answer", true)
        } else {
            fail("fallback overrides lrclib")
        }

        let lrc = NetEase.lyric(from: Data(payload.utf8)) ?? ""
        let lines = NetEase.lines(fromLRC: lrc, duration: 181) ?? []
        expect("netease drops the credits", lines.count == 2, "got \(lines.count)")
        expect("netease keeps the timings", lines.first.map { abs($0.start - 0.231) < 0.001 } ?? false)
        expect("netease keeps the words", lines.first?.text == "We go together", "got \(lines.first?.text ?? "nil")")

        // Plain words without timings are spread across the track instead of
        // being dropped, so a network-blocked LRCLIB still has something to show.
        let plain = "[by:someone]\nWe go together\nBetter than birds of a feather\nWe change the weather, yeah"
        let estimated = NetEase.lines(fromLRC: plain, duration: 181) ?? []
        expect("netease keeps plain lines", estimated.count == 3, "got \(estimated.count)")
        expect(
            "netease estimates the start",
            estimated.first.map { $0.start >= 0 && $0.start < 10 } ?? false
        )
        expect(
            "netease orders the estimates",
            zip(estimated, estimated.dropFirst()).allSatisfy { pair in pair.0.start < pair.1.start }
        )

        let searchURL = NetEase.searchURL(title: "Sucker", artist: "Jonas Brothers")?.absoluteString ?? ""
        expect(
            "netease search url",
            searchURL.contains("music.163.com/api/search/get") && searchURL.contains("s=Sucker%20Jonas%20Brothers"),
            searchURL
        )
    }

    /// The last fallback: its search, lyric candidates, base64 download, the
    /// match that picks the studio cut, and the order of the outcomes.
    private static func checkKugou() {
        let search = """
        {"data":{"info":[
            {"hash":"aaa","songname":"Sucker","singername":"Jonas Brothers","duration":181},
            {"hash":"bbb","songname":"Sucker (Live)","singername":"Jonas Brothers","duration":193},
            {"hash":"ccc","songname":"Sucker","singername":"Cover Band","duration":181}
        ]}}
        """
        let songs = Kugou.songs(from: Data(search.utf8))
        expect("kugou reads the search", songs.count == 3, "got \(songs.count)")
        expect("kugou reads the duration", songs.first.map { abs($0.duration - 181) < 0.01 } ?? false)

        let best = Kugou.best(of: songs, title: "Sucker", artist: "Jonas Brothers", duration: 181)
        expect("kugou picks the studio cut", best?.hash == "aaa", "got \(best?.hash ?? "nil")")
        let live = Kugou.best(of: songs, title: "Sucker (Live)", artist: "Jonas Brothers", duration: 193)
        expect("kugou picks the live cut", live?.hash == "bbb", "got \(live?.hash ?? "nil")")
        expect(
            "kugou ignores another song",
            Kugou.best(of: songs, title: "Sugar", artist: "Jonas Brothers", duration: 181) == nil
        )
        expect(
            "kugou refuses another artist",
            Kugou.best(of: [songs[2]], title: "Sucker", artist: "Jonas Brothers", duration: 181) == nil
        )
        expect("kugou ignores bad json", Kugou.songs(from: Data("{".utf8)).isEmpty)
        expect("kugou ignores a null result", Kugou.songs(from: Data(#"{"data":null}"#.utf8)).isEmpty)
        expect(
            "kugou skips a hit without a hash",
            Kugou.songs(from: Data(
                #"{"data":{"info":[{"songname":"Sucker","singername":"Jonas Brothers","duration":181}]}}"#.utf8
            )).isEmpty
        )

        // The lyric search gives an id and a key for the download; a
        // candidate without either cannot be used.
        let candidate = Kugou.candidate(from: Data("""
        {"candidates":[
            {"id":"163150886","accesskey":"9C191C524F421BBB7B9813CEEEE49341","song":"Sucker"},
            {"id":"","accesskey":"bad"},
            {"id":"2","accesskey":""}
        ]}
        """.utf8))
        expect("kugou reads the candidate", candidate?.id == "163150886")
        expect("kugou reads the access key", candidate?.accessKey == "9C191C524F421BBB7B9813CEEEE49341")
        expect(
            "kugou ignores an empty candidate list",
            Kugou.candidate(from: Data(#"{"candidates":[]}"#.utf8)) == nil
        )
        expect("kugou ignores bad candidate json", Kugou.candidate(from: Data("{".utf8)) == nil)

        // The download carries the words as base64.
        let lrc = "[00:00.00]Lyrics by：Someone\n[00:00.50]We go together\n[00:03.09]Better than birds of a feather\n[00:06.00]"
        let encoded = Data(lrc.utf8).base64EncodedString()
        let decoded = Kugou.lyric(from: Data("{\"status\":200,\"content\":\"\(encoded)\",\"fmt\":\"lrc\"}".utf8)) ?? ""
        expect("kugou decodes the download", decoded.contains("We go together"), decoded)
        let lines = LyricsCatalog.lines(fromLRC: decoded, duration: 181) ?? []
        expect("kugou drops the credits", lines.count == 2, "got \(lines.count)")
        expect("kugou keeps the timings", lines.first.map { abs($0.start - 0.50) < 0.001 } ?? false)
        expect("kugou keeps the words", lines.first?.text == "We go together", "got \(lines.first?.text ?? "nil")")
        expect(
            "kugou ignores a download error",
            Kugou.lyric(from: Data(#"{"status":400,"content":"","info":"Bad Request"}"#.utf8)) == nil
        )
        expect("kugou ignores bad download json", Kugou.lyric(from: Data("{".utf8)) == nil)

        let searchURL = Kugou.searchURL(title: "Sucker", artist: "Jonas Brothers")?.absoluteString ?? ""
        expect(
            "kugou search url",
            searchURL.contains("mobiles.kugou.com/api/v3/search/song")
                && searchURL.contains("keyword=Sucker%20Jonas%20Brothers"),
            searchURL
        )
        let lyricURL = Kugou.lyricSearchURL(hash: "abc", duration: 181)?.absoluteString ?? ""
        expect(
            "kugou lyric search url",
            lyricURL.contains("krcs.kugou.com/search")
                && lyricURL.contains("hash=abc") && lyricURL.contains("duration=181"),
            lyricURL
        )
        let downloadURL = Kugou.downloadURL(id: "163150886", accessKey: "KEY")?.absoluteString ?? ""
        expect(
            "kugou download url",
            downloadURL.contains("lyrics.kugou.com/download")
                && downloadURL.contains("id=163150886") && downloadURL.contains("accesskey=KEY")
                && downloadURL.contains("fmt=lrc"),
            downloadURL
        )

        // NetEase wins when it has the words; Kugou answers when it does not.
        if case .found(_, let source) = LyricsService.resolve(
            netEase: .found([LyricLine(start: 0, text: "words")]),
            kugou: .found([LyricLine(start: 0, text: "other")]),
            lrclibFailed: true
        ) {
            expect("netease beats kugou", source == .netEase)
        } else {
            fail("netease beats kugou")
        }
        if case .found(let fallback, let source) = LyricsService.resolve(
            netEase: .none,
            kugou: .found([LyricLine(start: 1, text: "words")]),
            lrclibFailed: true
        ) {
            expect("kugou fallback keeps the words", fallback.count == 1 && source == .kugou)
        } else {
            fail("kugou fallback loses the found lyrics")
        }
        if case .found(_, let source) = LyricsService.resolve(
            netEase: .unreachable,
            kugou: .found([LyricLine(start: 1, text: "words")]),
            lrclibFailed: true
        ) {
            expect("kugou answers when netease is down", source == .kugou)
        } else {
            fail("kugou does not answer when netease is down")
        }
        if case .notFound = LyricsService.resolve(netEase: .none, kugou: .unreachable, lrclibFailed: true) {
            expect("a netease answer keeps no lyrics", true)
        } else {
            fail("a netease answer misreports an empty answer")
        }
        if case .unreachable = LyricsService.resolve(
            netEase: .unreachable,
            kugou: .unreachable,
            lrclibFailed: true
        ) {
            expect("both fallbacks down report unreachable", true)
        } else {
            fail("both fallbacks down misreport a double miss")
        }
    }

    private static func checkWordTiming() {
        let lines = [
            LyricLine(start: 0, text: "me, damned if"),
            LyricLine(start: 4, text: "forget somethin'")
        ]
        let middle = LyricTiming.frame(at: 1.5, lines: lines)
        expect(
            "word timing picks the active word",
            middle.words.indices.contains(middle.activeWord) && middle.words[middle.activeWord] == "damned"
        )

        // A line-level stamp only says when the line begins. A short line sung
        // before a long instrumental has finished by the time the music has
        // moved on; its words must not keep surfacing across the silence.
        let gap = LyricTiming.frame(
            at: 2.5,
            lines: [
                LyricLine(start: 0, text: "one two three four"),
                LyricLine(start: 10, text: "next")
            ]
        )
        expect(
            "a long gap does not stretch a short line's words",
            gap.revealedWords == 4,
            "revealed \(gap.revealedWords) at 2.5s before the 10s stamp"
        )

        // A line's words are sung by syllable, not by letter: "Stephanie" is
        // three beats where "I'm" is one, and a comma takes a breath.
        expect(
            "words weigh their syllables",
            LyricWords.weight(of: "Stephanie") == 3 && LyricWords.weight(of: "I'm") == 1,
            "got \(LyricWords.weight(of: "Stephanie")) and \(LyricWords.weight(of: "I'm"))"
        )
        expect("a breath after punctuation weighs in", LyricWords.weight(of: "me,") == 1.5)
        let sung = [LyricLine(start: 0, text: "I am Stephanie")]
        expect(
            "the sung word follows the syllables",
            LyricTiming.frame(at: 1.0, lines: sung).activeWord == 1,
            "got \(LyricTiming.frame(at: 1.0, lines: sung).activeWord)"
        )
    }

    /// A line is held back until it is sung: the intro is empty, the first word
    /// arrives on its stamp and the next one joins it on its own.
    private static func checkIntro() {
        let lines = [
            LyricLine(start: 10, text: "hello"),
            LyricLine(start: 14, text: "world")
        ]
        let intro = LyricTiming.frame(at: 2.0, lines: lines)
        expect("the intro holds the first line ready", intro.index == 0 && intro.line?.text == "hello")
        expect("the intro keeps the words", intro.words == ["hello"], "got \(intro.words)")
        expect(
            "the intro reveals nothing",
            intro.progress == 0 && intro.wordProgress.allSatisfy { $0 == 0 }
                && intro.revealedWords == 0,
            "revealed \(intro.revealedWords)"
        )

        MainActor.assumeIsolated {
            let size = CGSize(width: 1512, height: 982)

            // Every style has to keep an unsung line off the stage, not only
            // the default one.
            for style in LyricsStyle.allCases {
                let view = LyricsCanvas(
                    lines: lines,
                    style: style,
                    theme: .black,
                    colors: AlbumPalette.colors(for: nil, theme: .black),
                    position: { _ in 2.0 },
                    paused: true
                )
                .frame(width: size.width, height: size.height)
                .background(LyricsTheme.black.background)
                expect(
                    "the intro leaves the \(style.title) style empty",
                    renderBitmap(view).flatMap(lightBounds) == nil
                )
            }

            // One line, four word stamps: the second render has to be the same
            // line with three words showing, so this measures accumulation
            // rather than the change to the next line.
            let accumulating = LRC.parse("""
            [00:10.00]<00:10.00>one <00:11.00>two <00:12.00>three <00:13.00>four
            [00:20.00]next
            """)
            @MainActor func render(_ lines: [LyricLine], at time: Double) -> NSBitmapImageRep? {
                let view = LyricsCanvas(
                    lines: lines,
                    style: .lines,
                    theme: .black,
                    colors: AlbumPalette.colors(for: nil, theme: .black),
                    position: { _ in time },
                    paused: true
                )
                .frame(width: size.width, height: size.height)
                .background(LyricsTheme.black.background)
                return renderBitmap(view)
            }

            guard let first = render(accumulating, at: 10.1), let firstInk = lightBounds(first),
                  let second = render(accumulating, at: 12.5), let secondInk = lightBounds(second) else {
                fail("the sung line draws nothing")
                return
            }
            let firstWidth = firstInk.maxX - firstInk.minX
            let secondWidth = secondInk.maxX - secondInk.minX
            expect(
                "the line grows word by word within one line",
                secondWidth > firstWidth,
                "widths \(firstWidth) and \(secondWidth)"
            )
        }
    }

    private static func checkCollage() {
        let lines = [
            LyricLine(start: 0, text: "one two three four"),
            LyricLine(start: 4, text: "five six"),
            LyricLine(start: 8, text: "seven eight nine ten"),
            LyricLine(start: 12, text: "eleven")
        ]
        let middle = LyricTiming.frame(at: 7.9, lines: lines)
        expect("collage frame is the short line", middle.index == 1, "got \(middle.index)")

        let entries = LyricsRenderer.collageEntries(of: middle, lines: lines)
        expect(
            "collage keeps the sung line and the line before",
            Set(entries.map(\.line)) == Set([0, 1]),
            "got \(Set(entries.map(\.line)).sorted())"
        )
        expect(
            "collage cuts the previous line's tail",
            entries.filter { $0.line == 0 }.map(\.word) == ["three", "four"],
            "got \(entries.filter { $0.line == 0 }.map(\.word))"
        )
        expect(
            "collage holds the next line until it is sung",
            entries.allSatisfy { $0.line != 2 },
            "got \(entries.filter { $0.line == 2 }.map(\.word))"
        )
        expect(
            "collage keeps the sung line whole once it is reached",
            entries.filter { $0.line == 1 }.map(\.word) == ["five", "six"],
            "got \(entries.filter { $0.line == 1 }.map(\.word))"
        )
        expect(
            "collage cuts the previous line smaller",
            entries.allSatisfy { entry in entry.line == 1 || entry.scale < 1 },
            "got \(entries.map(\.scale))"
        )

        let first = LyricTiming.frame(at: 0.2, lines: lines)
        let start = LyricsRenderer.collageEntries(of: first, lines: lines)
        expect(
            "collage at the first line has no past",
            Set(start.map(\.line)) == Set([0]),
            "got \(Set(start.map(\.line)).sorted())"
        )
        expect(
            "collage starts with the first word only",
            start.filter { $0.line == 0 }.map(\.word) == ["one"],
            "got \(start.filter { $0.line == 0 }.map(\.word))"
        )
    }

    private static func checkCollageSheet() {
        // The fit and the clip only show in what is drawn, so render a
        // four-word line and measure the sheet: it has to fill the stage
        // without running past its edges.
        MainActor.assumeIsolated {
            let lines = [
                LyricLine(start: 0, text: "I'm just like Stephanie"),
                LyricLine(start: 4, text: "I can't forget somethin'")
            ]
            let size = CGSize(width: 1512, height: 982)
            let view = LyricsCanvas(
                lines: lines,
                style: .collage,
                theme: .black,
                colors: AlbumPalette.colors(for: nil, theme: .black),
                position: { _ in 3.9 },
                paused: true
            )
            .frame(width: size.width, height: size.height)
            .background(LyricsTheme.black.background)

            guard let bitmap = renderBitmap(view) else {
                fail("collage does not render")
                return
            }

            guard let ink = lightBounds(bitmap) else {
                fail("collage draws nothing")
                return
            }

            let width = CGFloat(ink.maxX - ink.minX) / CGFloat(bitmap.pixelsWide)
            let height = CGFloat(ink.maxY - ink.minY) / CGFloat(bitmap.pixelsHigh)
            expect("collage fills the stage", height > 0.55, String(format: "height %.2f", height))
            expect(
                "collage stays inside the stage",
                width < 0.98 && height < 0.98,
                String(format: "width %.2f height %.2f", width, height)
            )
        }
    }

    private static func checkPalette() {
        let blue = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            NSColor(srgbRed: 0.36, green: 0.63, blue: 0.95, alpha: 1).setFill()
            rect.fill()
            NSColor(white: 0.5, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: 5, height: 16).fill()
            return true
        }

        guard let color = AlbumPalette.dominantColor(from: blue)?.usingColorSpace(.deviceRGB) else {
            fail("palette extraction returned nil")
            return
        }
        expect("palette is blue", color.hueComponent > 0.5 && color.hueComponent < 0.72, "hue \(color.hueComponent)")
        expect("palette is saturated", color.saturationComponent > 0.4, "sat \(color.saturationComponent)")

        let grey = NSImage(size: NSSize(width: 8, height: 8), flipped: false) { rect in
            NSColor(white: 0.4, alpha: 1).setFill()
            rect.fill()
            return true
        }
        expect("grey cover still yields a colour", AlbumPalette.dominantColor(from: grey) != nil)

        let greys = AlbumPalette.palette(from: grey) ?? []
        expect("grey collage has papers", greys.count >= 2, "got \(greys.count)")
        expect(
            "grey collage papers stay grey",
            greys.allSatisfy { ($0.usingColorSpace(.deviceRGB)?.saturationComponent ?? 1) < 0.25 }
        )

        let papers = AlbumPalette.palette(from: blue) ?? []
        expect("collage papers from the cover", papers.count >= 2, "got \(papers.count)")
        expect(
            "collage keeps a light paper",
            papers.contains { ($0.usingColorSpace(.deviceRGB)?.brightnessComponent ?? 0) > 0.8 }
        )

        // A sleeve like the lavender one: a large pale lavender field, indigo
        // lettering, and a small warm skin patch. The cover colour must come
        // from the area that covers most of the sleeve, not the warm patch.
        let lavender = NSImage(size: NSSize(width: 200, height: 200), flipped: false) { rect in
            NSColor(srgbRed: 0.82, green: 0.80, blue: 0.88, alpha: 1).setFill()
            rect.fill()
            NSColor(srgbRed: 0.16, green: 0.14, blue: 0.44, alpha: 1).setFill()
            NSRect(x: 12, y: 150, width: 176, height: 20).fill()
            NSRect(x: 12, y: 112, width: 176, height: 20).fill()
            NSColor(srgbRed: 0.62, green: 0.36, blue: 0.20, alpha: 1).setFill()
            NSRect(x: 70, y: 40, width: 56, height: 56).fill()
            return true
        }
        guard let picked = AlbumPalette.dominantColor(from: lavender)?.usingColorSpace(.deviceRGB) else {
            fail("lavender sleeve has no cover colour")
            return
        }
        expect(
            "a large lavender field beats a small warm patch",
            picked.hueComponent > 0.58 && picked.hueComponent < 0.8,
            "hue \(picked.hueComponent)"
        )

        MainActor.assumeIsolated {
            let track = Track(
                source: .music, title: "Lavender", artist: "", album: "",
                duration: 100, position: 0, isPlaying: true, artwork: lavender, filePath: nil
            )
            func relativeLuminance(_ color: Color) -> CGFloat {
                guard let rgb = NSColor(color).usingColorSpace(.deviceRGB) else { return 0 }
                func linear(_ channel: CGFloat) -> CGFloat {
                    channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
                }
                return 0.2126 * linear(rgb.redComponent)
                    + 0.7152 * linear(rgb.greenComponent)
                    + 0.0722 * linear(rgb.blueComponent)
            }
            let dark = relativeLuminance(AlbumPalette.colors(for: track, theme: .black).accent)
            let light = relativeLuminance(AlbumPalette.colors(for: track, theme: .white).accent)
            expect("the cover colour stays light on the black theme", dark >= 0.18, "luminance \(dark)")
            expect("the cover colour stays dark on the white theme", light <= 0.18, "luminance \(light)")
        }
    }

    private static func checkTrackParsing() {
        expect(
            "wire separator matches the scripts",
            trackSeparator.unicodeScalars.first?.value == 31,
            "got \(trackSeparator.unicodeScalars.first?.value ?? 0)"
        )

        let raw = "Title\u{1F}Artist\u{1F}Album\u{1F}210.5\u{1F}12.3\u{1F}playing"
        let track = NowPlayingService.parse(raw, source: .music)
        expect("track title/artist", track?.title == "Title" && track?.artist == "Artist")
        expect("track duration", track.map { abs($0.duration - 210.5) < 0.001 } ?? false)
        expect("track playing", track?.isPlaying == true)
        expect("no path for streams", track?.filePath == nil)

        let paused = NowPlayingService.parse("A\u{1F}B\u{1F}C\u{1F}100\u{1F}5\u{1F}paused", source: .spotify)
        expect("paused state", paused?.isPlaying == false)
        expect("bad record rejected", NowPlayingService.parse("only\u{1F}two", source: .music) == nil)
        let amazon = NowPlayingService.parse("A\u{1F}B\u{1F}C\u{1F}120\u{1F}4\u{1F}playing", source: .amazon)
        expect(
            "amazon track parsed",
            amazon?.source == .amazon && amazon?.title == "A" && amazon?.isPlaying == true
        )
        expect(
            "amazon is a listed player with its bundle id",
            PlaybackSource.players.contains(.amazon) && PlaybackSource.amazon.bundleID == "com.amazon.music"
        )
        expect(
            "amazon takes no transport commands",
            !PlaybackSource.amazon.isControllable && PlaybackSource.music.isControllable
                && PlaybackSource.spotify.isControllable
        )

        let music = NowPlayingService.parse(
            "T\u{1F}A\u{1F}B\u{1F}200\u{1F}1\u{1F}playing\u{1F}/Users/x/song.m4a",
            source: .music
        )
        expect("music file path", music?.filePath == "/Users/x/song.m4a")

        if case .denied = NowPlayingService.readResult(from: "!denied", source: .spotify) {
            print("ok   denied answer maps")
        } else {
            fail("denied answer maps")
        }
        if case .undecided = NowPlayingService.readResult(from: "!undecided", source: .music) {
            print("ok   undecided answer maps")
        } else {
            fail("undecided answer maps")
        }
        if case .idle = NowPlayingService.readResult(from: "", source: .music) {
            print("ok   empty answer is idle")
        } else {
            fail("empty answer is idle")
        }
    }

    /// The lyric clock is anchored when the player answered its read, not when
    /// the poll finished, so a slow read cannot pull the words back.
    private static func checkClock() {
        let base = Date(timeIntervalSinceReferenceDate: 1_000)
        var clock = Playhead()
        clock.start(at: 10, duration: 200, playing: true, at: base)
        expect(
            "the clock runs on the wall clock",
            abs(clock.position(at: base.addingTimeInterval(2)) - 12) < 0.001,
            "\(clock.position(at: base.addingTimeInterval(2)))"
        )

        // A read that finished two seconds after it answered still belongs to
        // the instant it answered: the clock is anchored there.
        clock.read(30, playing: true, at: base.addingTimeInterval(3), duration: 200)
        expect(
            "the clock is anchored when the player answered",
            abs(clock.position(at: base.addingTimeInterval(4)) - 31) < 0.001,
            "\(clock.position(at: base.addingTimeInterval(4)))"
        )

        // A reading inside the noise band leaves the running clock alone.
        clock.read(31.01, playing: true, at: base.addingTimeInterval(4), duration: 200)
        expect(
            "a reading inside the noise keeps the clock running",
            abs(clock.position(at: base.addingTimeInterval(5)) - 32) < 0.001,
            "\(clock.position(at: base.addingTimeInterval(5)))"
        )

        // A seek is taken at once, in both directions.
        clock.read(80, playing: true, at: base.addingTimeInterval(5), duration: 200)
        expect(
            "a forward seek is taken at once",
            abs(clock.position(at: base.addingTimeInterval(5)) - 80) < 0.001
        )
        clock.read(20, playing: true, at: base.addingTimeInterval(6), duration: 200)
        expect(
            "a backward seek is taken at once",
            abs(clock.position(at: base.addingTimeInterval(6)) - 20) < 0.001
        )

        // A pause stops the clock, and a resume starts from the player.
        clock.read(21, playing: false, at: base.addingTimeInterval(6.5), duration: 200)
        expect(
            "a pause stops the clock",
            abs(clock.position(at: base.addingTimeInterval(9)) - 21) < 0.001
        )
        clock.read(21.5, playing: true, at: base.addingTimeInterval(9), duration: 200)
        expect(
            "a resume starts from the player",
            abs(clock.position(at: base.addingTimeInterval(10)) - 22.5) < 0.001
        )

        // The track's end is the clock's end.
        clock.start(at: 195, duration: 200, playing: true, at: base)
        expect(
            "the clock stops at the track's end",
            clock.position(at: base.addingTimeInterval(20)) == 200
        )
    }

    /// `--sync` prints the clock, Music's own position, the words' source and
    /// the centred line, so one run tells a line-level drift from a word one.
    private static func checkSyncLine() {
        let lines = [
            LyricLine(start: 10, text: "hello there"),
            LyricLine(start: 14, text: "world")
        ]
        let frame = LyricTiming.frame(at: 13, lines: lines)
        let line = SyncReadout.syncLine(
            clock: 13,
            music: "11.98s playing",
            drift: "+0.02s",
            source: "online",
            frame: frame,
            lines: lines,
            duration: 21
        )
        expect(
            "sync line names the clock, Music and the drift",
            line.contains("clock 13.00s")
                && line.contains("music 11.98s playing")
                && line.contains("drift +0.02s"),
            line
        )
        // A run that lines up a late stream has to name the nudge: the same
        // clock with the words held back.
        let nudged = SyncReadout.syncLine(
            clock: 13,
            music: "11.98s playing",
            drift: "+0.02s",
            source: "online",
            frame: frame,
            lines: lines,
            duration: 21,
            offset: -0.3
        )
        expect("sync line names the offset", nudged.contains("offset -0.3s"), nudged)
        expect(
            "a last line still spans time",
            LyricTiming.end(
                of: 1,
                lines: [LyricLine(start: 0, text: "a"), LyricLine(start: 2, text: "b")]
            ) > 2
        )

        // A reading of 0.30 s taken 1.00 s ago while the clock runs at 12.40 s:
        // the clock is 11.10 s ahead of Music's own 1.30 s, so the words would
        // run late by that much.
        let (music, drift) = SyncReadout.musicLine(
            source: "Music",
            position: 0.30,
            playing: true,
            age: 1.00,
            clock: 12.40
        )
        expect(
            "a sync music line names the reading and its age",
            music.contains("Music 0.30s playing 1.0s ago"),
            music
        )
        expect("a sync drift names the clock's error", drift == "+11.10s", drift)
        let paused = SyncReadout.musicLine(
            source: "Music",
            position: 5,
            playing: false,
            age: 2,
            clock: 5
        )
        expect("a paused sync drift is unknown", paused.drift == "—", paused.drift)
        // A run started before play names the wait and keeps polling, so it
        // measures the drift once the song starts.
        expect(
            "a sync run waits for playback",
            SyncReadout.waiting(nil).contains("waiting for a song…")
                && SyncReadout.waiting(
                    Track(
                        source: .music, title: "T", artist: "A", album: "",
                        duration: 1, position: 0, isPlaying: false, artwork: nil, filePath: nil
                    )
                ).contains("is paused")
        )
        expect(
            "sync line names the source and the centred line",
            line.contains("source online")
                && line.contains("line 1/2 10.00..14.00 \"hello there\""),
            line
        )
        expect(
            "sync line names the track's length and the words' end",
            line.contains("track 21.0s") && line.contains("set ends 14.00s"),
            line
        )
        expect("sync line names the sung word", line.contains("word 2/2 \"there\""), line)
    }

    private static func checkLocalLyrics() {
        let fm = FileManager.default
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("np-lyrics-\(UUID().uuidString)", isDirectory: true)
        let folder = root.appendingPathComponent("folder", isDirectory: true)
        defer { try? fm.removeItem(at: root) }

        let lrc = "[00:01.00]local line one\n[00:02.50]local line two\n[00:04.00]local line three"
        let query = LyricsQuery(title: "Title", artist: "Artist", filePath: nil)

        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try lrc.write(to: folder.appendingPathComponent("Artist - Title.lrc"), atomically: true, encoding: .utf8)
            let folderHit = LocalLyrics.find(query, in: folder.path)
            expect("folder lyrics found", folderHit?.count == 3, "got \(folderHit?.count ?? -1)")

            let song = root.appendingPathComponent("song.m4a")
            try Data().write(to: song)
            try lrc.write(to: root.appendingPathComponent("song.lrc"), atomically: true, encoding: .utf8)
            let siblingHit = LocalLyrics.find(
                LyricsQuery(title: "Title", artist: "Artist", filePath: song.path),
                in: folder.path
            )
            expect("sibling lyrics found", siblingHit?.count == 3, "got \(siblingHit?.count ?? -1)")

            try fm.moveItem(
                at: folder.appendingPathComponent("Artist - Title.lrc"),
                to: folder.appendingPathComponent("ARTIST - TITLE.LRC")
            )
            let caseHit = LocalLyrics.find(query, in: folder.path)
            expect("case-insensitive lyrics found", caseHit?.count == 3, "got \(caseHit?.count ?? -1)")

            // BOM-less UTF-16LE, as written by many Windows tools.
            try? fm.removeItem(at: folder.appendingPathComponent("ARTIST - TITLE.LRC"))
            let utf16 = "[00:01.00]utf16 line one\n[00:02.00]utf16 line two"
            if let data = utf16.data(using: .utf16LittleEndian) {
                try data.write(to: folder.appendingPathComponent("Title.lrc"))
                let utf16Hit = LocalLyrics.find(query, in: folder.path)
                expect("utf16 lyrics found", utf16Hit?.count == 2, "got \(utf16Hit?.count ?? -1)")
            }

            // Metadata must never steer the read outside the folder.
            let secret = root.appendingPathComponent("secret.lrc")
            try lrc.write(to: secret, atomically: true, encoding: .utf8)
            let escaping = LocalLyrics.find(
                LyricsQuery(title: "../secret", artist: "../", filePath: nil),
                in: folder.path
            )
            expect("metadata cannot escape folder", escaping == nil)

            // A symlink placed in the folder must not read outside it either.
            try? fm.removeItem(at: folder.appendingPathComponent("Title.lrc"))
            let link = folder.appendingPathComponent("Artist - Title.lrc")
            try? fm.removeItem(at: link)
            try fm.createSymbolicLink(at: link, withDestinationURL: secret)
            let symlinkHit = LocalLyrics.find(query, in: folder.path)
            expect("symlink cannot escape folder", symlinkHit == nil)

            // An enhanced file keeps its offset and its word stamps through
            // the real lookup, not just through the parser.
            let enhanced = "[offset:+500]\n[00:10.00]<00:10.00>hello <00:11.50>world"
            try enhanced.write(
                to: folder.appendingPathComponent("Enhanced.lrc"),
                atomically: true,
                encoding: .utf8
            )
            let enhancedHit = LocalLyrics.find(
                LyricsQuery(title: "Enhanced", artist: "Artist", filePath: nil),
                in: folder.path
            )
            expect(
                "an enhanced file keeps its offset",
                enhancedHit?.first.map { abs($0.start - 9.5) < 0.001 } ?? false,
                "\(String(describing: enhancedHit?.first?.start))"
            )
            expect(
                "an enhanced file keeps its word stamps",
                enhancedHit?.first?.cues.map { $0.count == 2 && abs($0[1] - 11.0) < 0.001 } ?? false,
                "\(String(describing: enhancedHit?.first?.cues))"
            )

            let missing = LocalLyrics.find(
                LyricsQuery(title: "Nothing", artist: "Nobody", filePath: nil),
                in: folder.path
            )
            expect("missing lyrics are nil", missing == nil)
        } catch {
            fail("local lyrics setup: \(error)")
        }
    }

    /// The Dashboard's colour is its own setting: gray follows the system,
    /// black and white force their own appearance, and album takes a legible
    /// wash from the current cover or falls back to gray without one.
    private static func checkDashboardColor() {
        expect(
            "the dashboard offers four colours",
            DashboardColor.allCases.map(\.title) == ["Gray", "Black", "White", "Album"]
        )

        MainActor.assumeIsolated {
            let grayLight = DashboardAppearance.resolve(choice: .gray, track: nil, systemScheme: .light)
            expect(
                "gray follows a light system",
                !grayLight.isCustom && grayLight.scheme == .light && grayLight.appearanceName == nil
            )
            let grayDark = DashboardAppearance.resolve(choice: .gray, track: nil, systemScheme: .dark)
            expect(
                "gray follows a dark system",
                !grayDark.isCustom && grayDark.scheme == .dark && grayDark.appearanceName == nil
            )

            let black = DashboardAppearance.resolve(choice: .black, track: nil, systemScheme: .light)
            expect(
                "black is a dark custom window",
                black.isCustom && black.scheme == .dark && black.appearanceName == .darkAqua
            )
            let white = DashboardAppearance.resolve(choice: .white, track: nil, systemScheme: .dark)
            expect(
                "white is a light custom window",
                white.isCustom && white.scheme == .light && white.appearanceName == .aqua
            )
            expect(
                "a black dashboard uses light card labels",
                black.cardForeground == .white
            )
            expect(
                "a white dashboard uses dark card labels",
                white.cardForeground == .black
            )

            let noCover = DashboardAppearance.resolve(choice: .album, track: nil, systemScheme: .light)
            expect(
                "album falls back to gray without artwork",
                !noCover.isCustom && noCover.appearanceName == nil
            )

            guard let cover = syntheticCover() else {
                fail("dashboard colour: the sample cover did not draw")
                return
            }
            let track = Track(
                source: .music,
                title: "Colour Test",
                artist: "Notch Player",
                album: "Checks",
                duration: 100,
                position: 0,
                isPlaying: true,
                artwork: cover,
                filePath: nil
            )
            let album = DashboardAppearance.resolve(choice: .album, track: track, systemScheme: .light)
            expect(
                "album takes a dark cover into a dark window",
                album.isCustom && album.scheme == .dark,
                "\(album.scheme)"
            )
            expect(
                "the album choice has a cover swatch",
                DashboardAppearance.albumSwatch(for: track) != nil
            )

            let lightTrack = Track(
                source: .music,
                title: "Light Colour Test",
                artist: "Notch Player",
                album: "Checks",
                duration: 100,
                position: 0,
                isPlaying: true,
                artwork: solidCover(.white),
                filePath: nil
            )
            let lightAlbum = DashboardAppearance.resolve(
                choice: .album,
                track: lightTrack,
                systemScheme: .dark
            )
            expect(
                "album takes a light cover into a light window",
                lightAlbum.isCustom && lightAlbum.scheme == .light,
                "\(lightAlbum.scheme)"
            )
            expect(
                "a dark album surface uses light card labels",
                album.cardForeground == .white
            )
            expect(
                "a light album surface uses dark card labels",
                lightAlbum.cardForeground == .black
            )

            let settings = AppSettings.shared
            let previous = settings.dashboardColor
            defer { settings.dashboardColor = previous }
            let controller = DashboardWindowController(
                player: NowPlayingService(),
                lyrics: LyricsService(),
                settings: settings,
                api: APIClient(settings: settings)
            )
            expect("the dashboard window is titled Dashboard", controller.window?.title == "Dashboard")
            expect(
                "the dashboard keeps its minimum size",
                controller.window?.minSize == NSSize(width: 760, height: 520)
            )

            // The publisher emits before the setting is stored: this catches a
            // window that follows one choice behind.
            settings.dashboardColor = .black
            expect(
                "black reaches the dashboard window",
                controller.window?.appearance?.name == .darkAqua
            )
            settings.dashboardColor = .white
            expect(
                "white reaches the dashboard window",
                controller.window?.appearance?.name == .aqua
            )
        }
    }

    /// The album-art backgrounds: the three choices, the settings mapping that
    /// keeps Black/White on the lyric theme, and the dark-theme ink they force
    /// so the words stay white on any sleeve.
    private static func checkAlbumBackdrop() {
        expect(
            "album backgrounds offer the cover, the blurred cover, a custom blur and vinyl",
            AlbumBackground.allCases == [.cover, .blur, .custom, .vinyl]
        )
        expect(
            "every album background has a name and a detail",
            AlbumBackground.allCases.allSatisfy {
                !$0.title.isEmpty && !$0.detail.isEmpty
            }
        )
        expect(
            "the album art row offers Off, Cover, Blur, Custom and Vinyl",
            AlbumArtMode.allCases.map(\.title) == ["Off", "Cover", "Blur", "Custom", "Vinyl"]
        )
        expect(
            "every album art choice has a detail",
            AlbumArtMode.allCases.allSatisfy { !$0.detail.isEmpty }
        )
        expect(
            "Off has no album background and the other choices map to one",
            AlbumArtMode.off.album == nil
                && AlbumArtMode.cover.album == .cover
                && AlbumArtMode.blur.album == .blur
                && AlbumArtMode.custom.album == .custom
                && AlbumArtMode.vinyl.album == .vinyl
        )
        MainActor.assumeIsolated {
            let settings = AppSettings.shared
            let theme = settings.lyricsTheme
            let album = settings.albumArtMode
            let albumBlur = settings.albumBlur
            let desktopLyrics = settings.showLyricsOnDesktop
            defer {
                settings.albumArtMode = album
                settings.lyricsTheme = theme
                settings.albumBlur = albumBlur
                settings.showLyricsOnDesktop = desktopLyrics
            }
            settings.lyricsTheme = .white
            settings.albumArtMode = .off
            expect(
                "album art starts off",
                settings.albumBackground == nil
            )
            settings.albumArtMode = .cover
            expect(
                "choosing Cover turns the album art on and keeps the lyric theme",
                settings.albumBackground == .cover && settings.albumArtMode == .cover
                    && settings.lyricsTheme == .white
            )
            expect(
                "the album art choice is stored for relaunch",
                UserDefaults.standard.string(forKey: "np.albumBackground") == "cover"
            )
            settings.albumArtMode = .blur
            expect("choosing Blur stores it", settings.albumBackground == .blur)
            settings.albumArtMode = .custom
            expect(
                "choosing Custom stores it and keeps the stored blur",
                settings.albumBackground == .custom && settings.albumBlur == albumBlur
            )
            settings.albumBlur = 140
            expect(
                "the custom blur clamps to the top of its range",
                settings.albumBlur == 100
            )
            settings.albumBlur = -5
            expect(
                "the custom blur clamps to the bottom of its range",
                settings.albumBlur == 0
            )
            settings.albumBlur = 64.4
            expect(
                "the custom blur snaps to a whole percent and is stored for relaunch",
                settings.albumBlur == 64
                    && UserDefaults.standard.object(forKey: "np.albumBlur") as? Double == 64
            )
            settings.albumBlur = 50
            settings.albumArtMode = .vinyl
            expect("choosing Vinyl stores it", settings.albumBackground == .vinyl)
            settings.albumArtMode = .off
            expect(
                "choosing Off clears the album art",
                settings.albumBackground == nil && settings.albumArtMode == .off
                    && settings.lyricsTheme == .white
                    && UserDefaults.standard.object(forKey: "np.albumBackground") == nil
            )

            let whiteThemeCover = LyricsLook(
                style: .lines,
                theme: .white,
                backdrop: .noir,
                track: nil,
                albumBackground: .cover
            )
            expect(
                "an album background uses white ink on any stored theme",
                whiteThemeCover.ink == .white
                    && whiteThemeCover.flatBackground == LyricsTheme.black.background
                    && whiteThemeCover.stageTheme == .black
            )
            let whiteDefault = LyricsLook(
                style: .lines,
                theme: .white,
                backdrop: .noir,
                track: nil
            )
            expect(
                "the plain white stage stays untouched",
                whiteDefault.ink == .black && whiteDefault.stageTheme == .white
            )
            for style in LyricsStyle.allCases {
                let look = LyricsLook(
                    style: style,
                    theme: .white,
                    backdrop: .noir,
                    track: nil,
                    albumBackground: .vinyl
                )
                expect(
                    "the \(style.title) style sits on the desktop album art",
                    look.albumBackground == .vinyl && look.ink == .white
                        && look.stageTheme == .black
                        && look.flatBackground == LyricsTheme.black.background
                )
            }
            let flowersOnArt = LyricsLook(
                style: .flowers,
                theme: .white,
                backdrop: .noir,
                track: nil,
                albumBackground: .blur
            )
            expect(
                "Flowers drops its garden paper on the album art",
                flowersOnArt.flowers == nil
            )
            let cloudsOnArt = LyricsLook(
                style: .clouds,
                theme: .white,
                backdrop: .noir,
                track: nil,
                cloudsBackdrop: .sky,
                albumBackground: .blur
            )
            expect(
                "Clouds drops its sky on the album art",
                cloudsOnArt.clouds == nil
            )

            guard let cover = syntheticCover() else {
                fail("the synthetic sleeve did not draw")
                return
            }
            let track = Track(
                source: .music, title: "Album Backdrop", artist: "", album: "",
                duration: 100, position: 0, isPlaying: true, artwork: cover, filePath: nil
            )
            let look = LyricsLook(
                style: .lines,
                theme: .black,
                backdrop: .noir,
                track: track,
                albumBackground: .cover
            )
            expect(
                "the look carries the sleeve for the backdrop",
                look.artwork === cover && look.albumBackground == .cover
            )
            let customLook = LyricsLook(
                style: .lines,
                theme: .black,
                backdrop: .noir,
                track: track,
                albumBackground: .custom,
                albumBlur: 80
            )
            expect(
                "the look carries the custom blur amount",
                customLook.albumBackground == .custom && customLook.albumBlur == 80
            )

            let size = CGSize(width: 404, height: 184)
            @MainActor func backdrop(
                _ style: LyricsStyle,
                _ album: AlbumBackground?,
                blur: Double = 50
            ) -> Data? {
                let view = LyricsBackdrop(
                    look: LyricsLook(
                        style: style,
                        theme: .black,
                        backdrop: .noir,
                        track: track,
                        albumBackground: album,
                        albumBlur: blur
                    ),
                    paused: true
                )
                .frame(width: size.width, height: size.height)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 1
                return renderer.cgImage?.dataProvider?.data as Data?
            }
            let coverPixels = backdrop(.lines, .cover)
            let blurPixels = backdrop(.lines, .blur)
            let vinylPixels = backdrop(.lines, .vinyl)
            let flatPixels = backdrop(.lines, nil)
            expect(
                "the cover, blurred and vinyl backdrops all paint",
                coverPixels != nil && blurPixels != nil && vinylPixels != nil
            )
            expect(
                "each album backdrop differs from the flat stage and from each other",
                coverPixels != flatPixels
                    && blurPixels != flatPixels && vinylPixels != flatPixels
                    && coverPixels != blurPixels && coverPixels != vinylPixels
                    && blurPixels != vinylPixels
            )
            let sharpCustomPixels = backdrop(.lines, .custom, blur: 20)
            let softCustomPixels = backdrop(.lines, .custom, blur: 90)
            expect(
                "the custom album backdrop paints at different blur amounts",
                sharpCustomPixels != nil && softCustomPixels != nil
                    && sharpCustomPixels != flatPixels && softCustomPixels != flatPixels
                    && sharpCustomPixels != softCustomPixels
                    && sharpCustomPixels != blurPixels
            )
            // Every lyric style sits on the album art: the backdrop the style
            // paints on its own is replaced by the art when one is picked.
            for style in LyricsStyle.allCases {
                let art = backdrop(style, .cover)
                let own = backdrop(style, nil)
                expect(
                    "the \(style.title) backdrop becomes the album art",
                    art != nil && own != nil && art != own
                )
            }
            // Terminal and Newspaper Match Cut normally paint a full screen
            // or page; over the album art they keep only their words so the
            // art shows behind them.
            @MainActor func canvas(_ style: LyricsStyle, overArt: Bool) -> Data? {
                let view = LyricsCanvas(
                    lines: DemoLyrics.lines,
                    style: style,
                    theme: .black,
                    colors: AlbumPalette.colors(for: track, theme: .black),
                    position: { _ in 4.2 },
                    paused: true,
                    overAlbumArt: overArt
                )
                .frame(width: size.width, height: size.height)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 1
                return renderer.cgImage?.dataProvider?.data as Data?
            }
            let terminalOnArt = canvas(.terminal, overArt: true)
            let terminalOwn = canvas(.terminal, overArt: false)
            let paperOnArt = canvas(.newspaper, overArt: true)
            let paperOwn = canvas(.newspaper, overArt: false)
            expect(
                "Terminal and Newspaper Match Cut let the album art show behind their words",
                terminalOnArt != nil && terminalOwn != nil
                    && terminalOnArt != terminalOwn
                    && paperOnArt != nil && paperOwn != nil
                    && paperOnArt != paperOwn
            )

            // The desktop stage is the one owner of art alone: with the lyric
            // switch off, an album background still keeps the stage up and
            // turning the art off hides it again.
            settings.lyricsTheme = .black
            settings.showLyricsOnDesktop = false
            settings.albumArtMode = .cover
            let player = NowPlayingService()
            player.seedSample()
            let stage = LyricsStageController(
                player: player,
                lyrics: LyricsService(),
                settings: settings
            )
            defer {
                settings.albumArtMode = .off
                stage.sync()
            }
            stage.sync()
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            // The show path orders the panel front on a later turn, so wait
            // for it instead of guessing how busy the main queue is.
            func settleStage(until ready: () -> Bool) -> Bool {
                let deadline = Date().addingTimeInterval(1)
                while Date() < deadline {
                    if ready() { return true }
                    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                }
                return ready()
            }
            expect(
                "album art alone keeps the desktop stage up with lyrics off",
                settleStage { stage.isVisible }
            )
            settings.albumArtMode = .off
            stage.sync()
            expect(
                "turning the album art off hides the empty desktop stage",
                settleStage { !stage.isVisible }
            )
        }
    }

    /// A style that draws nothing must fail here rather than ship blank: each
    /// one is rendered at the island card's size and has to put ink down.
    @MainActor
    private static func checkDrawnStyles() {
        for style in LyricsStyle.allCases {
            let canvas = LyricsCanvas(
                lines: DemoLyrics.lines,
                style: style,
                theme: .black,
                colors: AlbumPalette.colors(for: nil, theme: .black),
                position: { _ in 4.2 },
                paused: true
            )
            .frame(width: 404, height: 184)
            let renderer = ImageRenderer(content: canvas)
            renderer.scale = 2
            expect(
                "the \(style.title) style puts ink down",
                renderer.cgImage.flatMap(visualMatrixInk) != nil
            )
        }

        // Native Apps: with a few lines behind the sung one, the stack shows a
        // note and the chat bubbles as well as the now playing card.
        let nativeView = LyricsCanvas(
            lines: DemoLyrics.lines,
            style: .native,
            theme: .black,
            colors: AlbumPalette.colors(for: nil, theme: .black),
            position: { _ in 9.5 },
            paused: true,
            trackTitle: "Him & I",
            trackArtist: "G-Eazy, Halsey"
        )
        .frame(width: 1512, height: 982)
        .background(NativePalette.background)
        let nativeBitmap = renderBitmap(nativeView, scale: 0.5)
        let hasNote = nativeBitmap.map { bitmap -> Bool in
            for y in stride(from: 0, to: bitmap.pixelsHigh, by: 2) {
                for x in stride(from: 0, to: bitmap.pixelsWide, by: 2) {
                    guard let colour = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)
                    else { continue }
                    if abs(colour.redComponent - 0.706) < 0.06
                        && abs(colour.greenComponent - 0.565) < 0.06
                        && abs(colour.blueComponent - 0.118) < 0.06 {
                        return true
                    }
                }
            }
            return false
        } ?? false
        expect("the native style shows a note behind the sung line", hasNote)

        // A single word that cannot wrap must still fit the card, however long
        // it is: the style shrinks it rather than letting it run off the edges.
        let long = LyricsCanvas(
            lines: [LyricLine(start: 0, text: "Supercalifragilisticexpialidocious")],
            style: .flowers,
            theme: .black,
            colors: AlbumPalette.colors(for: nil, theme: .black),
            position: { _ in 0.2 },
            paused: true
        )
        .frame(width: 404, height: 184)
        .background(Color.black)
        let longRenderer = ImageRenderer(content: long)
        longRenderer.scale = 2
        if let image = longRenderer.cgImage, let ink = visualMatrixInk(image) {
            expect(
                "the flowers style keeps a long word inside the card",
                ink.minX >= 4 && ink.maxX <= image.width - 4
                    && ink.minY >= 4 && ink.maxY <= image.height - 4,
                "ink \(ink.minX)...\(ink.maxX) x \(ink.minY)...\(ink.maxY)"
            )
        } else {
            fail("the flowers style drew a long word")
        }
    }

    /// The lyric offset: the shift is the listener's own, kept inside half a
    /// second and in tenths, and it moves the words on whichever surface
    /// draws them, not only a number in the settings.
    private static func checkLyricOffset() {
        expect(
            "offset: the shift moves the clock either way",
            abs(LyricTiming.shifted(10, by: 0.3) - 10.3) < 0.001
                && abs(LyricTiming.shifted(10, by: -0.4) - 9.6) < 0.001,
            "\(LyricTiming.shifted(10, by: -0.4))"
        )
        expect(
            "offset: the words never start before the track",
            LyricTiming.shifted(0.2, by: -0.5) == 0,
            "\(LyricTiming.shifted(0.2, by: -0.5))"
        )

        // The shift has to move which line is sung, so it is the lyric clock
        // and not a number kept beside it.
        let lines = DemoLyrics.lines
        let onTime = LyricTiming.frame(at: 7.3, lines: lines)
        let held = LyricTiming.frame(at: LyricTiming.shifted(7.3, by: -0.5), lines: lines)
        expect(
            "offset: the shift moves the sung line",
            onTime.index != held.index,
            "line \(onTime.index + 1) at both clocks"
        )
        expect(
            "offset: the settings keep it inside the range",
            AppSettings.clampedLyricOffset(2.5) == 0.5
                && AppSettings.clampedLyricOffset(-3) == -0.5,
            "\(AppSettings.clampedLyricOffset(2.5))"
        )
        expect(
            "offset: the settings keep it in tenths",
            AppSettings.clampedLyricOffset(0.234) == 0.2,
            "\(AppSettings.clampedLyricOffset(0.234))"
        )
        expect(
            "offset: a broken value shows no shift",
            AppSettings.clampedLyricOffset(.nan) == 0
                && AppSettings.clampedLyricOffset(.infinity) == 0,
            "\(AppSettings.clampedLyricOffset(.nan))"
        )

        MainActor.assumeIsolated {
            // The menu's two entries and the settings' stepper both move the
            // clock through this one call, so it is exercised rather than
            // only named.
            let settings = AppSettings.shared
            let previous = settings.lyricOffset
            defer { settings.lyricOffset = previous }

            settings.lyricOffset = 0
            settings.lyricOffset += LyricTiming.offsetStep
            expect(
                "offset: a nudge moves the clock a step",
                settings.lyricOffset == 0.1,
                "\(settings.lyricOffset)"
            )

            var changes = 0
            let sink = settings.objectWillChange.sink { _ in changes += 1 }
            settings.lyricOffset -= LyricTiming.offsetStep
            sink.cancel()
            expect(
                "offset: a nudge tells the views",
                changes > 0 && settings.lyricOffset == 0,
                "\(changes) changes, at \(settings.lyricOffset)"
            )

            settings.lyricOffset = LyricTiming.offsetRange.upperBound
            settings.lyricOffset += LyricTiming.offsetStep
            expect(
                "offset: a nudge stops at the limit",
                settings.lyricOffset == LyricTiming.offsetRange.upperBound,
                "\(settings.lyricOffset)"
            )
        }

        MainActor.assumeIsolated {
            let canvas = { (offset: Double) in
                LyricsCanvas(
                    lines: DemoLyrics.lines,
                    style: .lines,
                    theme: .black,
                    colors: AlbumPalette.colors(for: nil, theme: .black),
                    offset: offset,
                    position: { _ in 7.3 },
                    paused: true
                )
                .frame(width: 404, height: 184)
            }
            let onTime = pixels(canvas(0))
            let held = pixels(canvas(-0.5))
            expect(
                "offset: the island's line follows the shift",
                onTime != nil && held != nil && onTime != held,
                "the same frame at both clocks"
            )
        }
    }

    /// A render's pixels, so two clocks can be told apart.
    @MainActor
    private static func pixels(_ view: some View) -> Data? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        return renderer.cgImage?.dataProvider?.data as Data?
    }

    /// The widths the demo line's words really take at the island's label
    /// size, measured with the font the star style draws them in, so the
    /// whole-line clearance is measured from the line itself.
    private static func starWidths(of text: String, labelSize: CGFloat) -> [CGFloat] {
        let base = NSFont.systemFont(ofSize: labelSize, weight: .medium)
        let rounded = base.fontDescriptor.withDesign(.rounded)
            .flatMap { NSFont(descriptor: $0, size: labelSize) } ?? base
        return LyricScript.words(of: text).map { word in
            (String(word) as NSString).size(withAttributes: [.font: rounded]).width
        }
    }

    /// How many of a line's labels crowd one surface over the whole line,
    /// measured at that surface's own size with the font it draws, so a
    /// script with long words and a long full-screen line are held to the
    /// same clearance as the sample.
    private static func starClashes(_ text: String, size: CGSize) -> Int {
        let sky = LyricsRenderer.starLayout(for: text)
        guard !sky.isEmpty else { return 0 }
        let labelSize = LyricsRenderer.starLabelSize(words: sky.count, size: size)
        let activeSize = LyricsRenderer.starActiveLabelSize(
            labelSize,
            compact: size.width < LyricsRenderer.compactWidth
        )
        let widths = starWidths(of: text, labelSize: labelSize).map { $0 / 2 }
        let frame = LyricsRenderer.starSkyRect(for: size)
        let radius = LyricsRenderer.starRadius(for: size)
        var clashes = 0
        for step in 0...10 {
            let progress = Double(step) / 10
            let revealed = min(
                sky.count,
                max(1, Int((progress * Double(sky.count)).rounded(.up)))
            )
            let active = revealed - 1
            var shownWidths = Array(widths.prefix(revealed))
            if shownWidths.indices.contains(active), widths.indices.contains(active) {
                shownWidths[active] = widths[active] * activeSize / labelSize
            }
            clashes += LyricsRenderer.starLabelClashes(
                Array(
                    LyricsRenderer.starPoints(
                        sky, in: frame, progress: progress, radius: radius
                    ).prefix(revealed)
                ),
                widths: shownWidths,
                size: size,
                radius: radius,
                labelSize: labelSize,
                ringed: active,
                largeIndex: active,
                largeSize: activeSize
            )
        }
        return clashes
    }

    private static func checkStars() {
        let line = "low down turn the lights"
        let sky = LyricsRenderer.starLayout(for: line)
        expect("stars: one star per word", sky.count == 5, "\(sky.count)")
        expect(
            "stars: the sky reads left to right",
            zip(sky, sky.dropFirst()).allSatisfy { $0.x < $1.x },
            "\(sky.map(\.x))"
        )
        expect(
            "stars: every star is in the sky",
            sky.allSatisfy { (0.05...0.95).contains($0.x) && (0.05...0.95).contains($0.y) },
            "\(sky)"
        )
        expect(
            "stars: the same line draws the same sky",
            sky == LyricsRenderer.starLayout(for: line),
            "changed between draws"
        )
        expect(
            "stars: another line draws another sky",
            sky != LyricsRenderer.starLayout(for: "the lights turn down"),
            "same sky for another line"
        )

        // The constellation has to be a web, not only the line's chain: the
        // skipping links and the two long spars are what put connections
        // across the card.
        // Every offered face has to resolve, including Playfair's medium
        // instance, so the quiet labels never fall back to the system face.
        expect(
            "stars: every font option resolves",
            AppTypography.isAvailable && StarsFont.allCases.count == 3,
            "a Stars face is missing"
        )

        let edges = LyricsRenderer.starEdges(count: sky.count)
        expect(
            "stars: the constellation has more links than a path",
            edges.count > sky.count - 1,
            "\(edges.count) links for \(sky.count) stars"
        )
        expect(
            "stars: only the line's own stars are joined",
            edges.allSatisfy { $0.0 >= 0 && $0.0 < sky.count && $0.1 > $0.0 && $0.1 < sky.count },
            "\(edges)"
        )
        expect(
            "stars: the constellation has long spars",
            edges.contains { $0.1 - $0.0 >= 2 },
            "\(edges)"
        )
        expect(
            "stars: every constellation link is listed once",
            Set(edges.map { "\($0.0)-\($0.1)" }).count == edges.count,
            "\(edges)"
        )
        let four = LyricsRenderer.starEdges(count: 4)
        expect(
            "stars: four words still close the web",
            four.count == 6 && Set(four.map { "\($0.0)-\($0.1)" }).count == 6,
            "\(four)"
        )

        // The sky has to spread over the whole canvas rather than sit in a
        // band, and move over a line rather than stand still.
        let skies = (0..<12).map { LyricsRenderer.starLayout(for: "\(line) \($0)") }
        let ys = skies.flatMap { $0.map(\.y) }
        expect(
            "stars: the sky wanders over the canvas",
            (ys.max() ?? 0) - (ys.min() ?? 0) > 0.3,
            "\(ys.min() ?? 0)…\(ys.max() ?? 0)"
        )
        expect(
            "stars: a long line gives its labels room",
            LyricsRenderer.starLabelRoom(words: 17) < LyricsRenderer.starLabelRoom(words: 4),
            "the same room for 17 and 4 words"
        )
        expect(
            "stars: a short line keeps full labels",
            LyricsRenderer.starLabelRoom(words: 5) == 1,
            "\(LyricsRenderer.starLabelRoom(words: 5))"
        )
        let area = CGRect(x: 0, y: 0, width: 100, height: 100)
        let points = LyricsRenderer.starPoints(sky, in: area, progress: 0)
        expect(
            "stars: the sky moves with the line",
            points != LyricsRenderer.starPoints(sky, in: area, progress: 0.5),
            "the same sky at two times"
        )
        let crowded = (0..<25).map { "w\($0)" }
        let sky25 = LyricsRenderer.starLayout(for: crowded.joined(separator: " "))
        let crowdedSpots = LyricsRenderer.starLabels(
            LyricsRenderer.starPoints(sky25, in: area, progress: 0.5),
            widths: crowded.map { _ in 20 },
            size: CGSize(width: 404, height: 184),
            radius: 4,
            labelSize: 7
        )
        // The island's own frame with the longest line the sample sings, its
        // real per-word widths and the target rings moving through it: every
        // label has to stay clear at every clock of the line. The line, the
        // label size and the widths are the demo's own, measured from its
        // words rather than trusted from a table.
        let long = DemoLyrics.lines.last?.text ?? ""
        let skyLong = LyricsRenderer.starLayout(for: long)
        expect(
            "stars: the demo sings a long line",
            skyLong.count == 16,
            "\(skyLong.count) words"
        )
        let island = CGSize(width: 404, height: 174)
        let islandCrowding = starClashes(long, size: island)
        expect(
            "stars: the island's sky clears its header",
            LyricsRenderer.starSkyTop(compact: true) > 0.15,
            "\(LyricsRenderer.starSkyTop(compact: true))"
        )
        expect(
            "stars: the island's long line keeps every label clear",
            islandCrowding == 0,
            "\(islandCrowding) crowded labels"
        )
        let stage = CGSize(width: 1512, height: 982)
        let stageCrowding = starClashes(long, size: stage)
        expect(
            "stars: the full-screen long line keeps every label clear",
            stageCrowding == 0,
            "\(stageCrowding) crowded labels"
        )
        expect(
            "stars: every word keeps a label when crowded",
            crowdedSpots.count == 25 && crowdedSpots.allSatisfy { (0...184).contains($0.y) },
            "\(crowdedSpots.count) spots"
        )
        expect(
            "stars: the stars never leave the canvas",
            [0, 0.5, 1].allSatisfy { progress in
                LyricsRenderer.starPoints(sky, in: area, progress: progress)
                    .allSatisfy {
                        area.minX <= $0.x && $0.x <= area.maxX
                            && area.minY <= $0.y && $0.y <= area.maxY
                    }
            },
            "\(points)"
        )
        let starRadius: CGFloat = 4
        let inset = LyricsRenderer.starEdgeInset(for: starRadius)
        let ringedPoints = LyricsRenderer.starPoints(
            sky, in: area, progress: 0.9, radius: starRadius
        )
        expect(
            "stars: the active orbit stays on the canvas",
            ringedPoints.allSatisfy {
                (area.minX + inset...area.maxX - inset).contains($0.x)
                    && (area.minY + inset...area.maxY - inset).contains($0.y)
            },
            "\(ringedPoints) with inset \(inset)"
        )

        // The larger sung label has to sit outside the outer ring and the
        // crosshair, not just outside the star's dot. Check every clock of a
        // ten-word line against the same focus footprint used at the canvas
        // edge.
        let focusText = "every morning brings a new light on the open road"
        let focusSky = LyricsRenderer.starLayout(for: focusText)
        let focusSize = CGSize(width: 404, height: 174)
        let focusLabel = LyricsRenderer.starLabelSize(words: focusSky.count, size: focusSize)
        let focusActiveSize = LyricsRenderer.starActiveLabelSize(focusLabel, compact: true)
        let focusWidths = starWidths(of: focusText, labelSize: focusLabel).map { $0 / 2 }
        let focusFrame = LyricsRenderer.starSkyRect(for: focusSize)
        let focusRadius = LyricsRenderer.starRadius(for: focusSize)
        let focusReach = LyricsRenderer.starEdgeInset(for: focusRadius)
        var activeLabelOnOrbit = false
        for step in 0...10 {
            let progress = Double(step) / 10
            let revealed = min(
                focusSky.count,
                max(1, Int((progress * Double(focusSky.count)).rounded(.up)))
            )
            let active = revealed - 1
            var shownWidths = Array(focusWidths.prefix(revealed))
            shownWidths[active] = focusWidths[active] * focusActiveSize / focusLabel
            let points = LyricsRenderer.starPoints(
                focusSky, in: focusFrame, progress: progress, radius: focusRadius
            )
            let spots = LyricsRenderer.starLabels(
                Array(points.prefix(revealed)),
                widths: shownWidths,
                size: focusSize,
                radius: focusRadius,
                labelSize: focusLabel,
                ringed: active,
                largeIndex: active,
                largeSize: focusActiveSize
            )
            let rect = LyricsRenderer.starLabelRect(
                at: spots[active], halfWidth: shownWidths[active], height: focusActiveSize
            )
            let orbit = CGRect(
                x: points[active].x - focusReach,
                y: points[active].y - focusReach,
                width: focusReach * 2,
                height: focusReach * 2
            )
            if orbit.intersects(rect) { activeLabelOnOrbit = true }
        }
        expect(
            "stars: the active label clears its orbit",
            !activeLabelOnOrbit,
            "a sung label sits on the focus"
        )
    }

    /// Chinese and Japanese are written without spaces, so a line has to be
    /// cut by script rather than becoming one giant word — one huge star on
    /// the island, one huge word on the stage.
    private static func checkCJKSplit() {
        let japanese = "君の名前を呼ぶ"
        let chinese = "后来终于在眼泪中明白"
        expect(
            "cjk: a Japanese line is not one word",
            LyricScript.words(of: japanese).count > 1,
            "\(LyricScript.words(of: japanese))"
        )
        expect(
            "cjk: a Chinese line is not one word",
            LyricScript.words(of: chinese).count > 1,
            "\(LyricScript.words(of: chinese))"
        )
        expect(
            "cjk: the words keep the whole line",
            LyricScript.words(of: japanese).joined() == japanese
                && LyricScript.words(of: chinese).joined() == chinese,
            "\(LyricScript.words(of: japanese).joined())"
        )
        expect(
            "cjk: a line is cut at its particles",
            LyricScript.words(of: "君の名前を呼ぶ") == ["君の", "名前を", "呼ぶ"],
            "\(LyricScript.words(of: "君の名前を呼ぶ"))"
        )
        expect(
            "cjk: a verb is never cut in two",
            LyricScript.words(of: "君の名前を呼ぶ夜に") == ["君の", "名前を", "呼ぶ", "夜に"],
            "\(LyricScript.words(of: "君の名前を呼ぶ夜に"))"
        )
        expect(
            "cjk: punctuation stays with its word",
            LyricScript.words(of: "君は、走る") == ["君は、", "走る"],
            "\(LyricScript.words(of: "君は、走る"))"
        )
        expect(
            "cjk: a bracket stays with the word it opens",
            LyricScript.words(of: "「君は」走る") == ["「君は」", "走る"],
            "\(LyricScript.words(of: "「君は」走る"))"
        )
        expect(
            "cjk: a katakana word is not cut",
            LyricScript.words(of: "エレクトリック") == ["エレクトリック"],
            "\(LyricScript.words(of: "エレクトリック"))"
        )
        expect(
            "cjk: a phrase with no particle is still cut",
            LyricScript.words(of: "走り出したくなる").allSatisfy { $0.count <= LyricScript.phraseLimit },
            "\(LyricScript.words(of: "走り出したくなる"))"
        )
        expect(
            "cjk: a kana word with a particle inside it stays whole",
            LyricScript.words(of: "ありがとう") == ["ありがとう"]
                && LyricScript.words(of: "おにぎり") == ["おにぎり"]
                && LyricScript.words(of: "泣きながら") == ["泣きながら"],
            "\(LyricScript.words(of: "ありがとう")) \(LyricScript.words(of: "おにぎり")) \(LyricScript.words(of: "泣きながら"))"
        )
        expect(
            "cjk: a particle before a kanji still closes the phrase",
            LyricScript.words(of: "とても君を") == ["とても", "君を"],
            "\(LyricScript.words(of: "とても君を"))"
        )
        expect(
            "cjk: a kana phrase is not cut in the middle of a word",
            LyricScript.words(of: "これはとても") == ["これはとても"],
            "\(LyricScript.words(of: "これはとても"))"
        )
        expect(
            "cjk: a long kana run is cut at a particle",
            LyricScript.words(of: "いつまでもそばにいて") == ["いつまでも", "そばにいて"],
            "\(LyricScript.words(of: "いつまでもそばにいて"))"
        )
        expect(
            "cjk: a sentence-ending kana is not a cut inside a word",
            LyricScript.words(of: "さよならだけが人生だ") == ["さよならだけが", "人生だ"],
            "\(LyricScript.words(of: "さよならだけが人生だ"))"
        )
        let longKana = LyricScript.words(of: "ありがとうございます")
        expect(
            "cjk: a very long kana word is still cut at its cap",
            longKana.count > 1 && longKana.joined() == "ありがとうございます"
                && longKana.allSatisfy { $0.count <= LyricScript.phraseLimit },
            "\(longKana)"
        )
        expect(
            "cjk: a verb phrase is not cut before its ending",
            LyricScript.words(of: "涙が止まらないのは") == ["涙が", "止まらないのは"],
            "\(LyricScript.words(of: "涙が止まらないのは"))"
        )
        expect(
            "cjk: a whole phrase fits under the cap",
            LyricScript.words(of: "愛されたいだけ") == ["愛されたいだけ"],
            "\(LyricScript.words(of: "愛されたいだけ"))"
        )
        expect(
            "cjk: a particle early in a kana word is not a seam",
            LyricScript.words(of: "ひらがなだけのうた") == ["ひらがなだけ", "のうた"],
            "\(LyricScript.words(of: "ひらがなだけのうた"))"
        )
        expect(
            "cjk: a compound verb is cut where its second word starts",
            LyricScript.words(of: "立ち上がれ") == ["立ち", "上がれ"],
            "\(LyricScript.words(of: "立ち上がれ"))"
        )
        expect(
            "cjk: a mark at the start opens the word after it",
            LyricScript.words(of: "。君は") == ["。君は"],
            "\(LyricScript.words(of: "。君は"))"
        )
        expect(
            "cjk: a bracket after a word opens the next one",
            LyricScript.words(of: "君は(走る)") == ["君は", "(走る)"],
            "\(LyricScript.words(of: "君は(走る)"))"
        )
        expect(
            "cjk: a Latin line is still cut on its spaces",
            LyricScript.words(of: "keep the record") == ["keep", "the", "record"],
            "\(LyricScript.words(of: "keep the record"))"
        )
        expect(
            "cjk: a spaced CJK line keeps its own words",
            LyricScript.words(of: "君は 走る") == ["君は", "走る"],
            "\(LyricScript.words(of: "君は 走る"))"
        )

        // The island draws `frame.words`, so the timing and the sky have to
        // read the same words: one star for every phrase of the line.
        let lines = [LyricLine(start: 0, text: japanese), LyricLine(start: 6, text: "next line")]
        let frame = LyricTiming.frame(at: 1, lines: lines)
        expect(
            "cjk: the island gives the line one star a phrase",
            frame.words == LyricScript.words(of: japanese)
                && LyricsRenderer.starLayout(for: japanese).count == frame.words.count,
            "\(frame.words)"
        )
    }

    /// Chinese is written without spaces and has no particles like Japanese;
    /// its function words end a phrase the way a particle does, so a line is
    /// cut there and at its punctuation rather than every two characters.
    private static func checkChineseSplit() {
        expect(
            "chinese: a line is cut at its function words",
            LyricScript.words(of: "你是我的眼") == ["你是", "我的眼"],
            "\(LyricScript.words(of: "你是我的眼"))"
        )
        expect(
            "chinese: a phrase runs to its mark",
            LyricScript.words(of: "后来终于在眼泪中明白") == ["后来终于在", "眼泪中明白"],
            "\(LyricScript.words(of: "后来终于在眼泪中明白"))"
        )
        expect(
            "chinese: punctuation still closes a phrase",
            LyricScript.words(of: "我爱你，中国") == ["我爱你，", "中国"],
            "\(LyricScript.words(of: "我爱你，中国"))"
        )
        expect(
            "chinese: a line with no mark keeps one phrase",
            LyricScript.words(of: "我爱你中国") == ["我爱你中国"],
            "\(LyricScript.words(of: "我爱你中国"))"
        )
        expect(
            "chinese: a leading function word opens the phrase",
            LyricScript.words(of: "在雨中") == ["在雨中"],
            "\(LyricScript.words(of: "在雨中"))"
        )
        expect(
            "chinese: a long line is cut in phrases, not pairs",
            LyricScript.words(of: "让人猝不及防的东西") == ["让人猝不及防的", "东西"],
            "\(LyricScript.words(of: "让人猝不及防的东西"))"
        )
        expect(
            "chinese: a marker inside a word is not a cut",
            LyricScript.words(of: "你不了解我") == ["你不了解我"]
                && LyricScript.words(of: "了不起") == ["了不起"]
                && LyricScript.words(of: "着急的") == ["着急的"]
                && LyricScript.words(of: "着火了") == ["着火了"]
                && LyricScript.words(of: "了如指掌") == ["了如指掌"],
            "\(LyricScript.words(of: "你不了解我")) \(LyricScript.words(of: "了不起")) "
                + "\(LyricScript.words(of: "着急的")) \(LyricScript.words(of: "着火了")) "
                + "\(LyricScript.words(of: "了如指掌"))"
        )
        expect(
            "chinese: a longer phrase is given longer to sing",
            LyricWords.weight(of: "让人猝不及防的") > LyricWords.weight(of: "东西")
                && LyricWords.weight(of: "我的眼") == 3,
            "\(LyricWords.weight(of: "让人猝不及防的")) vs \(LyricWords.weight(of: "东西"))"
        )
        let timed = LyricTiming.frame(
            at: 2,
            lines: [
                LyricLine(start: 0, text: "让人猝不及防的东西"),
                LyricLine(start: 4, text: "next line")
            ]
        )
        expect(
            "chinese: the long phrase is still being sung at half time",
            timed.words.count == 2
                && timed.wordProgress.first.map { $0 > 0.4 && $0 < 0.95 } == true
                && timed.activeWord == 0,
            "\(timed.wordProgress) active \(timed.activeWord)"
        )
        expect(
            "chinese: a verb 过 is not a phrase mark",
            LyricScript.words(of: "过马路") == ["过马路"],
            "\(LyricScript.words(of: "过马路"))"
        )
        expect(
            "chinese: a function word inside a verb is not a cut",
            LyricScript.words(of: "很在乎你") == ["很在乎你"]
                && LyricScript.words(of: "不在乎你") == ["不在乎你"]
                && LyricScript.words(of: "我在意你") == ["我在意你"]
                && LyricScript.words(of: "别在意他") == ["别在意他"],
            "\(LyricScript.words(of: "很在乎你")) \(LyricScript.words(of: "不在乎你")) "
                + "\(LyricScript.words(of: "我在意你")) \(LyricScript.words(of: "别在意他"))"
        )
        expect(
            "chinese: 呢 in a word is not a sentence mark",
            LyricScript.words(of: "呢喃着") == ["呢喃着"]
                && LyricScript.words(of: "呢喃的歌") == ["呢喃的歌"],
            "\(LyricScript.words(of: "呢喃着")) \(LyricScript.words(of: "呢喃的歌"))"
        )
        expect(
            "chinese: a marker still ends the phrase it belongs to",
            LyricScript.words(of: "他走了以后我才明白") == ["他走了", "以后我才明白"],
            "\(LyricScript.words(of: "他走了以后我才明白"))"
        )
        expect(
            "chinese: a line with a space is still cut",
            LyricScript.words(of: "十年之前我不认识你 (live)")
                == ["十年之前", "我不认识你", "(live)"]
                && LyricScript.words(of: "hello world") == ["hello", "world"],
            "\(LyricScript.words(of: "十年之前我不认识你 (live)")) "
                + "\(LyricScript.words(of: "hello world"))"
        )
        // A line that changes script mid-way joins only at the seam: each
        // run's words go through the line's join as the run is added, so a
        // lone character either side of the boundary joins across it
        // (hello|你) and a run's own words keep the cut they were given
        // (I|爱你).
        let seams = [
            "I爱你", "你好I爱", "hello你", "你hello", "在live", "live在",
            "君は(走る)", "hello，世界", "「hello」", "live《『【日あ", "live("
        ]
        let seamCuts = [
            ["I", "爱你"], ["你好I爱"], ["hello你"], ["你", "hello"], ["在live"],
            ["live在"], ["君は", "(走る)"], ["hello，", "世界"], ["「hello」"],
            ["live", "《『", "【日あ"], ["live("]
        ]
        expect(
            "chinese: a line that changes script joins only at the seam",
            seams.map { LyricScript.words(of: $0) } == seamCuts,
            "\(seams.map { LyricScript.words(of: $0) })"
        )

        // A cut never tears a word at a prefix: where 每 is cut from the word
        // it opens (the boundary is not a dictionary word end: 每|个, 每|天),
        // it moves to the next word, which is cut at the dictionary's own
        // end where it passes the cap. A boundary the dictionary ends a word
        // on (每每, 每次|每|「个一) is not a tear, so the cut stays there.
        let prefixed = [
            "我们不一样每个人都有不同的境遇", "我们不一样每个人都", "每个人",
            "每每「想起」", "每「你", "每次每「个一"
        ]
        let prefixedCuts = [
            ["我们不一样", "每个人都有", "不同的", "境遇"],
            ["我们不一样", "每个人都"],
            ["每个人"],
            ["每每", "「想起」"],
            ["每", "「你"],
            ["每次每", "「个一"]
        ]
        expect(
            "chinese: a cut never tears a word at 每",
            prefixed.map { LyricScript.words(of: $0) } == prefixedCuts,
            "\(prefixed.map { LyricScript.words(of: $0) })"
        )

        // The cut's own words are final before any line is assembled: the
        // join is part of the Chinese cut, not something the line adds later.
        expect(
            "chinese: the cut's own words are already joined",
            ChineseCut.words(of: "你，眼") == ["你，眼"]
                && ChineseCut.words(of: "你眼") == ["你眼"]
                && ChineseCut.words(of: "你是我的眼") == ["你是", "我的眼"],
            "\(ChineseCut.words(of: "你，眼")) \(ChineseCut.words(of: "你眼")) "
                + "\(ChineseCut.words(of: "你是我的眼"))"
        )

        // Where the cap had to break a clause, the system's tokenizer decides:
        // 没有 stays one word, and 十年之前 / 我不认识你 reads as it is sung.
        // These two pin its grouping; a line the rule cuts well is not cut
        // again, so 你是|我的眼 keeps the rule's cut.
        let repaired: [(String, [String])] = [
            ("十年之前我不认识你", ["十年之前", "我不认识你"]),
            ("我的心里只有你没有他", ["我的心里", "只有你", "没有他"])
        ]
        for (line, expected) in repaired {
            expect(
                "chinese: the dictionary cuts \(line)",
                LyricScript.words(of: line) == expected,
                "\(LyricScript.words(of: line))"
            )
        }
        expect(
            "chinese: a line the rule cuts well is not cut again",
            LyricScript.words(of: "你是我的眼") == ["你是", "我的眼"]
                && LyricScript.words(of: "我的你的他的谁的她的")
                    == ["我的", "你的", "他的", "谁的", "她的"]
                && LyricScript.words(of: "时间都去哪儿了") == ["时间都去哪儿了"]
                && LyricScript.words(of: "一起走过的日子") == ["一起走过的", "日子"]
                && LyricScript.words(of: "我在人民广场吃着炸鸡")
                    == ["我在", "人民广场吃着", "炸鸡"]
                && LyricScript.words(of: "你是我心中最美的云彩")
                    == ["你是", "我心中最美的", "云彩"]
                && LyricScript.words(of: "如果当时我们能不那么倔强")
                    == ["如果当时我们", "能不那么倔强"]
                && LyricScript.words(of: "我曾难自拔于世界之大")
                    == ["我曾难自拔于", "世界之大"]
                && LyricScript.words(of: "大河向东流哇天上的星星参北斗")
                    == ["大河向东流哇", "天上的", "星星参北斗"]
                && LyricScript.words(of: "转眼就只剩下满脸的皱纹了")
                    == ["转眼就只剩下", "满脸的", "皱纹了"],
            "\(LyricScript.words(of: "你是我的眼"))"
                + " \(LyricScript.words(of: "我的你的他的谁的她的"))"
                + " \(LyricScript.words(of: "时间都去哪儿了"))"
                + " \(LyricScript.words(of: "一起走过的日子"))"
                + " \(LyricScript.words(of: "我在人民广场吃着炸鸡"))"
                + " \(LyricScript.words(of: "你是我心中最美的云彩"))"
                + " \(LyricScript.words(of: "如果当时我们能不那么倔强"))"
                + " \(LyricScript.words(of: "我曾难自拔于世界之大"))"
                + " \(LyricScript.words(of: "大河向东流哇天上的星星参北斗"))"
                + " \(LyricScript.words(of: "转眼就只剩下满脸的皱纹了"))"
        )
        expect(
            "chinese: a star past the join is cut again",
            LyricScript.words(of: "十年之前我不的了") == ["十年之前", "我不的了"],
            "\(LyricScript.words(of: "十年之前我不的了"))"
        )
        expect(
            "chinese: the dictionary groups a clause into phrases",
            ChineseDictionary.words(of: "十年之前我不认识你") == ["十年之前", "我不认识你"]
                && ChineseDictionary.words(of: "") == [],
            "\(ChineseDictionary.words(of: "十年之前我不认识你")) "
                + "\(ChineseDictionary.words(of: ""))"
        )

        // The measured corpus keeps every word whole: no cut inside a word
        // (没有, 脑海), no star of one character, and no word past the join.
        let corpus = LyricsCorpus.lines.map(\.text) + ["十年之前我不的了"]
        var torn: [String] = []
        var lone: [String] = []
        var pastJoin: [String] = []
        for line in corpus {
            let parts = LyricScript.words(of: line)
            var cuts: Set<Int> = []
            var at = 0
            for part in parts {
                at += part.count
                cuts.insert(at)
            }
            for compound in LyricsCorpus.compounds {
                var search = line.startIndex
                while let found = line.range(of: compound, range: search..<line.endIndex) {
                    let start = line.distance(from: line.startIndex, to: found.lowerBound)
                    let end = start + compound.count
                    if cuts.contains(where: { $0 > start && $0 < end }) {
                        torn.append("\(line):\(compound)")
                    }
                    search = found.upperBound
                }
            }
            lone += parts.filter { $0.count == 1 }.map { "\(line):\($0)" }
            pastJoin += parts
                .filter { $0.count > LyricScript.phraseLimit + 1 }
                .map { "\(line):\($0)" }
        }
        expect(
            "chinese: the corpus keeps every word whole",
            torn.isEmpty && lone.isEmpty && pastJoin.isEmpty,
            "torn \(torn) lone \(lone) long \(pastJoin)"
        )

        // Every Chinese phrase keeps its label clear on the island's card at
        // every clock of its line, including a line of short phrases.
        for line in ["后来终于在眼泪中明白", "你是我的眼", "让人猝不及防的东西",
                     "我的你的他的谁的", "时间都去哪儿了", "夜空中最亮的星",
                     "我们一起去看看", "我的你的他的谁的她的",
                     "十年之前我不认识你", "我的心里只有你没有他",
                     "因为爱情不会轻易悲伤", "为了你而祈祷而祝福而感动",
                     "终于你身影消失在人海尽头", "转眼就只剩下满脸的皱纹了"] {
            let clashes = starClashes(line, size: CGSize(width: 404, height: 174))
            expect(
                "chinese: the island keeps every label clear — \(line)",
                clashes == 0,
                "\(clashes) crowded in \(LyricScript.words(of: line))"
            )
        }
    }

    /// The measured lyric corpus, in the repo: the rule's cut and the shipped
    /// cut for every line the comparison was made on, plus the torn words each
    /// leaves. This is the evidence the hybrid cut was chosen on.
    private static func checkChineseCorpus() {
        var missedRule: [String] = []
        var missedCut: [String] = []
        var broken: [String] = []
        for line in LyricsCorpus.lines {
            let rule = ChineseCut.ruleWords(of: line.text)
            let cut = LyricScript.words(of: line.text)
            if rule != line.rule { missedRule.append("\(line.text): \(rule)") }
            if cut != line.cut { missedCut.append("\(line.text): \(cut)") }
            if cut.joined() != line.text { broken.append(line.text) }
        }
        expect(
            "corpus: the rule still cuts every measured line the same",
            missedRule.isEmpty,
            missedRule.joined(separator: " | ")
        )
        expect(
            "corpus: the shipped cut still matches its measurement",
            missedCut.isEmpty,
            missedCut.joined(separator: " | ")
        )
        expect(
            "corpus: every measured line keeps its characters",
            broken.isEmpty,
            broken.joined(separator: ", ")
        )
        // Measured from the live cuts, not the recorded columns: the rule
        // tears one word on this corpus (没有) and the shipped cut none.
        let ruleTears = torn(in: LyricsCorpus.lines.map { ($0.text, ChineseCut.ruleWords(of: $0.text)) })
        let cutTears = torn(in: LyricsCorpus.lines.map { ($0.text, LyricScript.words(of: $0.text)) })
        expect(
            "corpus: the shipped cut tears fewer words than the rule",
            cutTears == 0 && ruleTears == 1,
            "rule \(ruleTears), shipped \(cutTears)"
        )
    }

    /// How many times a cut splits one of the corpus's words in two.
    private static func torn(in lines: [(text: String, words: [String])]) -> Int {
        var count = 0
        for line in lines {
            var cuts: Set<Int> = []
            var at = 0
            for word in line.words {
                at += word.count
                cuts.insert(at)
            }
            for compound in LyricsCorpus.compounds {
                var search = line.text.startIndex
                while let found = line.text.range(of: compound, range: search..<line.text.endIndex) {
                    let start = line.text.distance(from: line.text.startIndex, to: found.lowerBound)
                    let end = start + compound.count
                    if cuts.contains(where: { $0 > start && $0 < end }) { count += 1 }
                    search = found.upperBound
                }
            }
        }
        return count
    }

    /// Arabic and Hebrew read right to left, so their lines have to lay out
    /// the other way: the first word on the right, and the stars walking
    /// leftwards across the card.
    private static func checkRightToLeft() {
        expect(
            "rtl: an Arabic line reads right to left",
            LyricScript.direction(of: "يا حبيبي") == .rightToLeft,
            "\(LyricScript.direction(of: "يا حبيبي"))"
        )
        expect(
            "rtl: a Hebrew line reads right to left",
            LyricScript.direction(of: "שלום עולם") == .rightToLeft,
            "\(LyricScript.direction(of: "שלום עולם"))"
        )
        expect(
            "rtl: a Latin line still reads left to right",
            LyricScript.direction(of: "keep the record") == .leftToRight,
            "\(LyricScript.direction(of: "keep the record"))"
        )
        expect(
            "rtl: an opening bracket does not decide the direction",
            LyricScript.direction(of: "(يا حبيبي)") == .rightToLeft,
            "\(LyricScript.direction(of: "(يا حبيبي)"))"
        )
        expect(
            "rtl: the words are still cut on their spaces",
            LyricScript.words(of: "يا حبيبي") == ["يا", "حبيبي"],
            "\(LyricScript.words(of: "يا حبيبي"))"
        )

        let line = "يا حبيبي الليلة"
        let sky = LyricsRenderer.starLayout(for: line)
        expect(
            "rtl: the sky reads right to left",
            sky.count == 3 && zip(sky, sky.dropFirst()).allSatisfy { $0.x > $1.x },
            "\(sky.map(\.x))"
        )
        expect(
            "rtl: every star stays in the sky",
            sky.allSatisfy { (0.05...0.95).contains($0.x) && (0.05...0.95).contains($0.y) },
            "\(sky)"
        )
        let right = LyricsRenderer.rowPlacement(
            [0, 1],
            widths: [10, 20],
            spacing: 2,
            centreX: 100,
            rightToLeft: true
        )
        expect(
            "rtl: the first word of a row is rightmost",
            right.count == 2
                && right[0].index == 1 && right[0].x == 94
                && right[1].index == 0 && right[1].x == 111,
            "\(right.map { ($0.index, $0.x) })"
        )
        let left = LyricsRenderer.rowPlacement(
            [0, 1],
            widths: [10, 20],
            spacing: 2,
            centreX: 100,
            rightToLeft: false
        )
        expect(
            "rtl: a Latin row still reads left to right",
            left.first?.index == 0 && left.last?.index == 1,
            "\(left.map { ($0.index, $0.x) })"
        )

        // The collage draws one block per line, so each block has to take its
        // direction from its own line rather than from the words it kept.
        let lines = [
            LyricLine(start: 0, text: "يا حبيبي الليلة"),
            LyricLine(start: 4, text: "keep the record spinning")
        ]
        let entries = LyricsRenderer.collageEntries(
            of: LyricTiming.frame(at: 5, lines: lines),
            lines: lines
        )
        expect(
            "rtl: the collage knows which way each line reads",
            !entries.isEmpty
                && entries.filter { $0.line == 0 }.allSatisfy(\.rightToLeft)
                && entries.filter { $0.line == 1 }.allSatisfy { !$0.rightToLeft },
            "\(entries.map { ($0.line, $0.rightToLeft) })"
        )
    }

    private static func checkWrapping() {
        let rows = LyricsRenderer.rowBreaks(widths: [200, 200, 200], maxWidth: 450, spacing: 10)
        expect("wrap row count", rows.count == 2, "got \(rows)")
        expect("wrap first row", rows.first == [0, 1], "got \(rows)")

        let long = Array(repeating: CGFloat(120), count: 12)
        let many = LyricsRenderer.rowBreaks(widths: long, maxWidth: 500, spacing: 8)
        let widest = many.map { row in
            row.reduce(CGFloat(0)) { $0 + long[$1] } + 8 * CGFloat(max(row.count - 1, 0))
        }.max() ?? 0
        expect("wrap respects width", widest <= 500, "widest row \(widest)")
    }

    private static func checkScriptsCompile() {
        for (index, script) in AppleScripts.all.enumerated() {
            let directory = NSTemporaryDirectory()
            let id = UUID().uuidString
            let source = directory + "np-script-\(id).applescript"
            let output = directory + "np-script-\(id).scpt"
            do {
                try script.write(toFile: source, atomically: true, encoding: .utf8)
            } catch {
                fail("script \(index) not written")
                continue
            }

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osacompile")
            process.arguments = ["-o", output, source]
            let errorPipe = Pipe()
            process.standardError = errorPipe
            process.standardOutput = Pipe()

            do {
                try process.run()
            } catch {
                fail("script \(index) launch")
                continue
            }
            let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            try? FileManager.default.removeItem(atPath: source)
            try? FileManager.default.removeItem(atPath: output)

            if process.terminationStatus != 0 {
                let message = String(data: errorData, encoding: .utf8) ?? ""
                fail("script \(index) does not compile: \(message.trimmingCharacters(in: .whitespacesAndNewlines))")
            }
        }
        print("appleScripts: \(AppleScripts.all.count) compiled")

        // Amazon Music has no AppleScript dictionary, so its read is a
        // JavaScript for Automation script. It has to run and answer either
        // nothing or the six fields the shared parser expects.
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", AppleScripts.amazonRead]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let out = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let sep = Character(UnicodeScalar(31)!)
            let fields = out.split(separator: sep, omittingEmptySubsequences: false)
            expect(
                "amazon read script runs",
                process.terminationStatus == 0 && (out.isEmpty || fields.count == 6),
                "status \(process.terminationStatus), \(fields.count) fields"
            )
        } catch {
            fail("amazon read script launch")
        }
    }

    private static func checkStub() {
        guard let feedData = get("http://127.0.0.1:8787/update.json"),
              let feed = try? JSONSerialization.jsonObject(with: feedData) as? [String: Any],
              let version = feed["version"] as? String else {
            fail("stub feed unreachable")
            return
        }
        print("stub feed version \(version)")

        guard let keyData = get("http://127.0.0.1:8787/api/pubkey"),
              let keyObject = try? JSONSerialization.jsonObject(with: keyData) as? [String: Any],
              let keyBase64 = keyObject["publicKey"] as? String,
              let rawKey = Data(base64Encoded: keyBase64),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: rawKey) else {
            fail("stub public key unreadable")
            return
        }

        var request = URLRequest(url: URL(string: "http://127.0.0.1:8787/api/check")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["device": "selftest", "kind": "mac", "code": ""])
        guard let result = perform(request), result.status == 200, let data = result.data,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = (object["payload"] as? String).flatMap({ Data(base64Encoded: $0) }),
              let signature = (object["signature"] as? String).flatMap({ Data(base64Encoded: $0) }) else {
            fail("stub check failed")
            return
        }
        expect("stub signature verifies", key.isValidSignature(signature, for: payload))
    }

    // MARK: - Helpers

    /// Rasterises a view so its drawn pixels can be measured; 1x unless a
    /// check needs a hairline resolved. Called from the isolated checks; the
    /// bitmap itself is not Sendable.
    @MainActor
    static func renderBitmap(
        _ view: some View,
        scale: CGFloat = 1
    ) -> NSBitmapImageRep? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation else { return nil }
        return NSBitmapImageRep(data: tiff)
    }

    /// The bounding box of every pixel that is not black, at half resolution.
    private static func lightBounds(_ bitmap: NSBitmapImageRep) -> (minX: Int, minY: Int, maxX: Int, maxY: Int)? {
        var minX = bitmap.pixelsWide
        var minY = bitmap.pixelsHigh
        var maxX = -1
        var maxY = -1
        for y in stride(from: 0, to: bitmap.pixelsHigh, by: 2) {
            for x in stride(from: 0, to: bitmap.pixelsWide, by: 2) {
                guard let color = bitmap.colorAt(x: x, y: y) else { continue }
                guard color.brightnessComponent > 0.04 else { continue }
                minX = min(minX, x)
                minY = min(minY, y)
                maxX = max(maxX, x)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= 0 else { return nil }
        return (minX, minY, maxX, maxY)
    }

    /// Whether any pixel in the rectangle is not black.
    private static func hasInk(_ bitmap: NSBitmapImageRep, x columns: Range<Int>, y rows: Range<Int>) -> Bool {
        for row in rows where row < bitmap.pixelsHigh {
            for column in columns where column < bitmap.pixelsWide {
                guard let color = bitmap.colorAt(x: column, y: row) else { continue }
                if color.brightnessComponent > 0.04 { return true }
            }
        }
        return false
    }

    static func expect(_ name: String, _ condition: Bool, _ detail: String = "") {
        if condition {
            print("ok   \(name)")
        } else {
            fail(name + (detail.isEmpty ? "" : " (\(detail))"))
        }
    }

    static func fail(_ message: String) {
        print("FAIL \(message)")
        failures.append(message)
    }

    private static func get(_ url: String) -> Data? {
        guard let parsed = URL(string: url) else { return nil }
        return perform(URLRequest(url: parsed))?.data
    }

    private static func perform(_ request: URLRequest) -> (data: Data?, status: Int)? {
        let semaphore = DispatchSemaphore(value: 0)
        var result: (Data?, Int)?
        var mutable = request
        mutable.timeoutInterval = 6

        URLSession.shared.dataTask(with: mutable) { data, response, _ in
            result = (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
            semaphore.signal()
        }.resume()

        _ = semaphore.wait(timeout: .now() + 8)
        guard let result else { return nil }
        return (result.0, result.1)
    }
}
#endif
