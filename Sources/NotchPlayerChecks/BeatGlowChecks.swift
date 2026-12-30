#if DEBUG
import AppKit
import CoreAudio
import Foundation
import SwiftUI
@testable import NotchPlayerCore

/// Beat Glow is four distinct lights, an audio-driven envelope and a picker
/// that writes the choice. These checks pin each part: the names, the shapes
/// the user can see, the way a beat rises and fades, and a real click on the
/// Dashboard card.
extension SelfTest {
    @MainActor
    static func checkBeatGlow() {
        checkBeatGlowStyles()
        checkBeatGlowSignal()
        checkBeatGlowPixels()
        checkBeatGlowAlbumTint()
        checkBeatGlowPage()
    }

    // MARK: - Styles

    @MainActor
    private static func checkBeatGlowStyles() {
        expect(
            "beat glow: four styles",
            BeatGlowStyle.allCases.map(\.title) == ["Rim", "Edges", "Corners", "Sides"],
            "\(BeatGlowStyle.allCases.map(\.title))"
        )
        expect(
            "beat glow: every style describes itself",
            BeatGlowStyle.allCases.allSatisfy { !$0.subtitle.isEmpty }
        )
        expect(
            "beat glow: the rim runs round the screen",
            BeatGlowStyle.rim.subtitle == "A line of light running round the screen"
        )
        expect(
            "beat glow: the sides run down both edges",
            BeatGlowStyle.sides.subtitle == "Smooth lines down both sides"
        )

        let stage = BeatGlowController.level.rawValue
        let icons = Int(CGWindowLevelForKey(.desktopIconWindow))
        let wallpaper = Int(CGWindowLevelForKey(.desktopWindow))
        expect("beat glow: the light is above the wallpaper", stage > wallpaper, "level \(stage)")
        expect("beat glow: the light stays under desktop icons", stage < icons, "level \(stage)")

        let settings = AppSettings.shared
        let previousStyle = settings.beatGlowStyle
        let previousEnabled = settings.beatGlowEnabled
        defer {
            settings.beatGlowStyle = previousStyle
            settings.beatGlowEnabled = previousEnabled
        }
        // The tap is not started here: the switch stays off, so a check run
        // can never prompt for system audio.
        settings.beatGlowEnabled = false
        settings.beatGlowStyle = .corners
        expect(
            "beat glow: a picked style is stored",
            UserDefaults.standard.string(forKey: "np.beatGlowStyle") == "corners",
            "\(UserDefaults.standard.string(forKey: "np.beatGlowStyle") ?? "nil")"
        )
    }

    // MARK: - Signal

    private static func checkBeatGlowSignal() {
        let quiet = BeatSignal()
        let rest = quiet.sample(at: 0)
        expect(
            "beat glow: silence keeps a resting light",
            rest.level >= BeatGlowLook.resting && rest.level < 0.2,
            "\(rest.level)"
        )

        quiet.ingest(peak: 0.8, bass: 0.2)
        let loud = quiet.sample(at: 0.05)
        expect(
            "beat glow: a loud buffer raises the light",
            loud.level > rest.level + 0.3,
            "rest \(rest.level), loud \(loud.level)"
        )
        let faded = quiet.sample(at: 0.3)
        expect(
            "beat glow: the light falls after the buffer",
            faded.level < loud.level && faded.level > rest.level,
            "loud \(loud.level), after \(faded.level)"
        )

        // A bass rise over the running low level is the kick, not just any
        // loudness: a bright vocal must not flare as a beat.
        let beats = BeatSignal()
        beats.ingest(peak: 0.6, bass: 0.05)
        _ = beats.sample(at: 1.0)
        beats.ingest(peak: 0.6, bass: 0.4)
        let hit = beats.sample(at: 1.05)
        expect(
            "beat glow: a bass jump is a beat",
            hit.beat > 0.5,
            "beat \(hit.beat)"
        )

        let flashing = BeatSignal()
        flashing.triggerFlash()
        let flash = flashing.sample(at: 2.0)
        expect(
            "beat glow: a style change flashes the screen",
            flash.beat > 0.5,
            "beat \(flash.beat)"
        )
        // The envelope is frame-based: one second of silence is sixty frames
        // at the glow's own rate, not one long jump.
        var fadedBeat = 1.0
        for frame in 1...60 {
            fadedBeat = flashing.sample(at: 2.0 + Double(frame) / 60).beat
        }
        expect(
            "beat glow: one flash fades",
            fadedBeat < 0.1,
            "beat \(fadedBeat)"
        )

        // Every screen draws from one 60 Hz bucket, so a flash and a beat
        // cannot land on the display that happened to render first.
        let shared = BeatSignal()
        _ = shared.sample(at: 30.0)
        shared.triggerFlash()
        let sameBucket = shared.sample(at: 30.001)
        let sameBucketAgain = shared.sample(at: 30.004)
        expect(
            "beat glow: two screens read one frame",
            sameBucket == sameBucketAgain && sameBucket.beat == 0,
            "\(sameBucket) and \(sameBucketAgain)"
        )
        let nextBucket = shared.sample(at: 30.02)
        let nextBucketAgain = shared.sample(at: 30.025)
        expect(
            "beat glow: a flash reaches both screens",
            nextBucket.beat > 0.5 && nextBucket == nextBucketAgain,
            "first \(nextBucket), second \(nextBucketAgain)"
        )

        checkBeatGlowBuffers()
    }

    /// The HAL hands the tap stereo float buffers in either layout. Reading
    /// them is the only place the light meets real samples, so both layouts
    /// are driven here: a low tone has to count as sound, and silence must
    /// not be mistaken for it.
    private static func checkBeatGlowBuffers() {
        let rate = 48_000.0
        let frames = 1_024
        let tone = (0..<frames).map { frame in
            Float(sin(2 * Double.pi * 80 * Double(frame) / rate)) * 0.4
        }
        let interleaved = tone.flatMap { [$0, $0] }

        func read(
            _ signal: BeatSignal,
            channels: [[Float]],
            interleaved: Bool
        ) {
            let (list, memory) = beatBufferList(channels, interleaved: interleaved)
            defer {
                memory.forEach { $0.deallocate() }
                free(list.unsafeMutablePointer)
            }
            let bass = BeatBassFilter(sampleRate: rate)
            for _ in 0..<8 {
                BeatListener.read(
                    UnsafePointer(list.unsafeMutablePointer),
                    interleaved: interleaved,
                    bass: bass,
                    into: signal
                )
            }
        }

        let stereo = BeatSignal()
        read(stereo, channels: [interleaved], interleaved: true)
        expect(
            "beat glow: the tap's interleaved buffers reach the light",
            stereo.consumeSignal()
        )
        expect(
            "beat glow: the tap's samples drive the glow",
            stereo.sample(at: 10.0).level > 0.4,
            "level \(stereo.sample(at: 10.0).level)"
        )

        let split = BeatSignal()
        read(split, channels: [tone, tone], interleaved: false)
        expect(
            "beat glow: the tap's split buffers reach the light",
            split.consumeSignal()
        )
        expect(
            "beat glow: the split buffers drive the glow",
            split.sample(at: 20.0).level > 0.4,
            "level \(split.sample(at: 20.0).level)"
        )

        let quiet = BeatSignal()
        read(quiet, channels: [Array(repeating: Float(0), count: frames * 2)], interleaved: true)
        expect(
            "beat glow: silence from the tap is not a signal",
            !quiet.consumeSignal()
        )
        expect(
            "beat glow: silence leaves the light at rest",
            quiet.sample(at: 40.0).level < 0.2,
            "level \(quiet.sample(at: 40.0).level)"
        )
    }

    /// A small AudioBufferList over the check's own sample memory, matching
    /// the layout the tap reports: one interleaved buffer, or one per channel.
    private static func beatBufferList(
        _ channels: [[Float]],
        interleaved: Bool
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
                mNumberChannels: interleaved ? 2 : 1,
                mDataByteSize: UInt32(channel.count * MemoryLayout<Float>.size),
                mData: raw
            )
            memory.append(raw)
        }
        return (list, memory)
    }

    // MARK: - Pixels

    /// Each style has to put light where its name says, and darkness in the
    /// middle: four cards that all drew one halo would pass a mere ink check.
    @MainActor
    private static func checkBeatGlowPixels() {
        let size = CGSize(width: 220, height: 140)

        func shot(_ style: BeatGlowStyle) -> NSBitmapImageRep? {
            renderBitmap(
                BeatGlowPicture(style: style, level: 0.95)
                    .frame(width: size.width, height: size.height)
                    .background(Color.black),
                scale: 1
            )
        }

        func light(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) -> Double {
            guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else {
                return 0
            }
            return Double(max(color.redComponent, max(color.greenComponent, color.blueComponent)))
        }

        let centre = (110, 70)
        for style in BeatGlowStyle.allCases {
            guard let bitmap = shot(style) else {
                fail("beat glow: the \(style.title) preview does not render")
                continue
            }
            let peak = stride(from: 0, to: bitmap.pixelsWide, by: 2).flatMap { x in
                stride(from: 0, to: bitmap.pixelsHigh, by: 2).map { y in
                    light(bitmap, x, y)
                }
            }.max() ?? 0
            expect(
                "beat glow: the \(style.title) preview puts light down",
                peak > 0.35,
                "peak \(peak)"
            )
            expect(
                "beat glow: the \(style.title) preview keeps its middle dark",
                light(bitmap, centre.0, centre.1) < 0.14,
                "\(light(bitmap, centre.0, centre.1))"
            )
        }

        guard let rim = shot(.rim),
              let edges = shot(.edges),
              let corners = shot(.corners),
              let sides = shot(.sides) else {
            fail("beat glow: the four previews do not render")
            return
        }

        // The rim is a line; the edges wash inward from the same border.
        let rimLine = light(rim, 60, 5)
        let rimInside = light(rim, 60, 24)
        let edgesLine = light(edges, 60, 5)
        let edgesInside = light(edges, 60, 24)
        expect(
            "beat glow: the rim draws a bright line",
            rimLine > 0.45,
            "\(rimLine)"
        )
        expect(
            "beat glow: the rim's inside stays dark",
            rimInside < edgesInside - 0.08,
            "rim \(rimInside), edges \(edgesInside)"
        )
        expect(
            "beat glow: the edges wash inward from every edge",
            edgesInside > 0.14 && edgesLine > 0.3,
            "line \(edgesLine), inside \(edgesInside)"
        )

        // Corners are brightest at the corner; the middle of an edge is not.
        let corner = light(corners, 8, 8)
        let cornerEdge = light(corners, 110, 6)
        expect(
            "beat glow: the corners glow out of the corners",
            corner > 0.35 && corner > cornerEdge + 0.1,
            "corner \(corner), edge \(cornerEdge)"
        )

        // Sides light both vertical edges and leave the top and middle quiet.
        let left = light(sides, 6, 70)
        let right = light(sides, 213, 70)
        let top = light(sides, 110, 6)
        expect(
            "beat glow: the sides light both edges",
            left > 0.3 && right > 0.3,
            "left \(left), right \(right)"
        )
        expect(
            "beat glow: the sides leave the top and middle quiet",
            top < 0.14 && light(sides, 110, 70) < 0.14,
            "top \(top)"
        )
    }

    // MARK: - Album tint

    /// The edge light follows the current cover: a blue sleeve paints blue
    /// light, and the hot pink stays the fallback when there is no artwork.
    @MainActor
    private static func checkBeatGlowAlbumTint() {
        func cover(_ color: NSColor) -> NSImage {
            NSImage(size: NSSize(width: 200, height: 200), flipped: false) { rect in
                color.setFill()
                rect.fill()
                return true
            }
        }
        func components(_ color: Color) -> (red: CGFloat, green: CGFloat, blue: CGFloat)? {
            guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
            return (rgb.redComponent, rgb.greenComponent, rgb.blueComponent)
        }

        let pink = BeatGlowLook.color
        expect(
            "beat glow: with no track the light stays hot pink",
            BeatGlowLook.tint(for: nil) == pink
        )
        let bare = Track(
            source: .music, title: "No Cover", artist: "", album: "",
            duration: 100, position: 0, isPlaying: true, artwork: nil, filePath: nil
        )
        expect(
            "beat glow: a track without artwork stays hot pink",
            BeatGlowLook.tint(for: bare) == pink
        )

        let blue = Track(
            source: .music, title: "Blue Cover", artist: "", album: "",
            duration: 100, position: 0, isPlaying: true,
            artwork: cover(NSColor(srgbRed: 0.08, green: 0.20, blue: 0.90, alpha: 1)),
            filePath: nil
        )
        let tint = BeatGlowLook.tint(for: blue)
        guard let tintRGB = components(tint), let pinkRGB = components(pink) else {
            fail("beat glow: the album tint did not resolve to a colour")
            return
        }
        expect(
            "beat glow: a blue cover tints the light blue",
            tintRGB.blue > tintRGB.red + 0.15,
            "tint \(tintRGB)"
        )
        expect(
            "beat glow: the album tint replaces the hot pink",
            abs(tintRGB.red - pinkRGB.red) > 0.1 || abs(tintRGB.blue - pinkRGB.blue) > 0.1,
            "tint \(tintRGB), pink \(pinkRGB)"
        )

        // The drawn glow has to use the tint, not only report it.
        let size = CGSize(width: 220, height: 140)
        guard let bitmap = renderBitmap(
            BeatGlowPicture(style: .rim, level: 0.95, color: tint)
                .frame(width: size.width, height: size.height)
                .background(Color.black),
            scale: 1
        ), let pixel = bitmap.colorAt(x: 60, y: 5)?.usingColorSpace(.sRGB) else {
            fail("beat glow: the tinted rim preview does not render")
            return
        }
        expect(
            "beat glow: the drawn rim carries the album colour",
            pixel.blueComponent > pixel.redComponent + 0.1,
            "red \(pixel.redComponent), green \(pixel.greenComponent), blue \(pixel.blueComponent)"
        )
    }

    // MARK: - Dashboard

    /// The real page, opened by a real window, then a real click on a card.
    /// Nothing sets the style directly, so a card that lost its click, or a
    /// page that still shows Coming Soon, fails here.
    @MainActor
    private static func checkBeatGlowPage() {
        let settings = AppSettings.shared
        let previousStyle = settings.beatGlowStyle
        let previousEnabled = settings.beatGlowEnabled
        defer {
            settings.beatGlowStyle = previousStyle
            settings.beatGlowEnabled = previousEnabled
            settings.dashboardVisible = false
        }
        // Off for the whole check: the page must never open the audio tap, so
        // a check run cannot ask macOS for system audio.
        settings.beatGlowEnabled = false
        settings.beatGlowStyle = .rim
        settings.dashboardVisible = false
        CheckFrames.regions = [:]

        setenv("NP_DASHBOARD_PANE", Pane.beatGlow.rawValue, 1)
        defer { unsetenv("NP_DASHBOARD_PANE") }

        let controller = DashboardWindowController(
            player: NowPlayingService(),
            lyrics: LyricsService(),
            settings: settings,
            api: APIClient(settings: settings)
        )
        guard let window = controller.window else {
            fail("beat glow: the dashboard window is missing")
            return
        }
        window.orderFrontRegardless()
        window.contentView?.layoutSubtreeIfNeeded()
        defer { window.orderOut(nil) }
        settle(0.8)
        settings.dashboardVisible = false
        settle(0.2)

        guard let row = CheckFrames.regions["beat-glow-styles"] else {
            fail("beat glow: the page never reported its style row")
            return
        }
        let visible = window.convertToScreen(window.contentLayoutRect)
        expect(
            "beat glow: the style row sits above the fold",
            visible.contains(row),
            "row \(row), visible \(visible)"
        )

        var frames: [BeatGlowStyle: CGRect] = [:]
        for style in BeatGlowStyle.allCases {
            guard let frame = CheckFrames.regions["beat-glow-style-\(style.rawValue)"] else {
                fail("beat glow: the \(style.title) card never reported its frame")
                continue
            }
            frames[style] = frame
            expect(
                "beat glow: the \(style.title) card sits in the style row",
                row.contains(frame) && visible.contains(frame),
                "card \(frame), row \(row)"
            )
        }
        guard frames.count == 4 else { return }
        let ordered = BeatGlowStyle.allCases.compactMap { frames[$0] }
        expect(
            "beat glow: the four cards share one row",
            zip(ordered, ordered.dropFirst()).allSatisfy { first, next in
                abs(first.midY - next.midY) < 1 && next.minX > first.minX
            },
            "\(ordered)"
        )

        guard let corners = frames[.corners] else { return }
        click(at: CGPoint(x: corners.midX, y: corners.midY), in: window)
        settle(0.3)
        if settings.beatGlowStyle != .corners {
            // An inactive window takes its first click to activate, as on any
            // Mac; the check activates and presses again.
            activate(window)
            click(
                at: CGPoint(
                    x: (CheckFrames.regions["beat-glow-style-corners"] ?? corners).midX,
                    y: (CheckFrames.regions["beat-glow-style-corners"] ?? corners).midY
                ),
                in: window
            )
            settle(0.3)
        }
        expect(
            "beat glow: clicking a card picks its style",
            settings.beatGlowStyle == .corners,
            "got \(settings.beatGlowStyle.rawValue)"
        )
        expect(
            "beat glow: picking a style does not start the tap",
            settings.beatGlowEnabled == false
        )
    }

    // MARK: - Window helpers

    @MainActor
    private static func activate(_ window: NSWindow) {
        if NSApp.activationPolicy() == .prohibited {
            NSApp.setActivationPolicy(.accessory)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        settle(0.3)
    }

    @MainActor
    private static func click(at screenPoint: CGPoint, in window: NSWindow) {
        let point = window.convertPoint(
            fromScreen: NSPoint(x: screenPoint.x, y: screenPoint.y)
        )
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            guard let event = NSEvent.mouseEvent(
                with: type,
                location: point,
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: 1,
                pressure: type == .leftMouseDown ? 1 : 0
            ) else { continue }
            window.sendEvent(event)
        }
    }

    @MainActor
    private static func settle(_ seconds: Double) {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            _ = RunLoop.current.run(
                mode: .default,
                before: min(deadline, Date().addingTimeInterval(0.05))
            )
            Thread.sleep(forTimeInterval: 0.002)
        }
    }
}
#endif
