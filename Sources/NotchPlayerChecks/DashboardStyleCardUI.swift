#if DEBUG
import AppKit
import Foundation
import SwiftUI
@testable import NotchPlayerCore

/// The Lyrics picker driven the way a listener drives it: the Dashboard opens
/// on the Lyrics page, the check clicks the Clouds card with a real mouse
/// event, and then reads the preview's own pixels out of the window before and
/// after each choice. Nothing sets `lyricsStyle` directly, so a card that lost
/// its click, or a preview that stopped observing the selection, fails here.
///
/// The button and preview frames come from the debug-only reporter the views
/// carry: SwiftUI publishes frames to the accessibility server only, and this
/// binary has no Accessibility permission, so the check uses the frames the
/// views laid out at rather than synthetic system input.
extension SelfTest {
    @MainActor
    static func checkCloudsStyleCard() {
        let settings = AppSettings.shared
        let previousStyle = settings.lyricsStyle
        let previousBackdrop = settings.cloudsBackdrop
        let previousTheme = settings.lyricsTheme
        defer {
            settings.lyricsStyle = previousStyle
            settings.cloudsBackdrop = previousBackdrop
            settings.lyricsTheme = previousTheme
        }
        settings.lyricsStyle = .lines
        settings.cloudsBackdrop = .theme
        settings.lyricsTheme = .black
        settings.dashboardVisible = false
        CheckFrames.regions = [:]
        let previousPolicy = NSApp.activationPolicy()
        defer {
            if NSApp.activationPolicy() != previousPolicy {
                NSApp.setActivationPolicy(previousPolicy)
            }
        }

        // The pane is a debug hook the packaged UI check already uses; it keeps
        // this check on the picker instead of hunting the sidebar.
        setenv("NP_DASHBOARD_PANE", Pane.lyrics.rawValue, 1)
        defer { unsetenv("NP_DASHBOARD_PANE") }

        let controller = DashboardWindowController(
            player: NowPlayingService(),
            lyrics: LyricsService(),
            settings: settings,
            api: APIClient(settings: settings)
        )
        guard let window = controller.window else {
            fail("the dashboard window is missing")
            return
        }
        // The check runs at the window's own default size. The Lyrics page is
        // taller than it, so a control that fell below the fold would report
        // a frame outside the window and the click below would miss it.
        window.orderFrontRegardless()
        window.contentView?.layoutSubtreeIfNeeded()
        defer {
            settings.dashboardVisible = false
            window.orderOut(nil)
        }
        settle(0.8)
        // Ordering the window front marks the Dashboard visible, which starts
        // the preview's clock. Pause it again once the window is up, so the
        // captures below show one representative frame instead of whichever
        // frame of the demo the wall clock happened to pick.
        settings.dashboardVisible = false
        settle(0.2)

        // The fold proof below is only about the size the window opens at, so
        // pin that size. The window is designed around a 940 × 760 content
        // rect; the hosting view's preferred height settles the opened one at
        // 788, 28 more, and the running app opens the Dashboard at the same
        // size. A check that enlarged the window itself, or a page that pushed
        // the settle higher, fails here instead of passing the fold vacuously.
        let content = window.contentLayoutRect.size
        expect(
            "the Dashboard opens at its default 940 × 788",
            abs(content.width - 940) < 1 && abs(content.height - 788) < 1,
            "\(content)"
        )

        guard let clouds = CheckFrames.regions["style-clouds"] else {
            fail("the Clouds card never reported its frame")
            return
        }
        guard let preview = CheckFrames.regions["lyrics-preview"] else {
            fail("the preview never reported its frame")
            return
        }
        let screen = window.frame
        expect("the Clouds card sits inside the Dashboard", screen.contains(clouds), "\(clouds) in \(screen)")
        expect("the preview sits inside the Dashboard", screen.contains(preview), "\(preview) in \(screen)")
        expect(
            "the preview sits under the style grid",
            preview.maxY <= clouds.minY + 1,
            "preview \(preview), card \(clouds)"
        )

        guard let before = windowBitmap(window),
              let previewBefore = averageColor(before, of: preview, in: window) else {
            fail("the Dashboard window could not be captured")
            return
        }

        // A real click on the card: the window's own event queue, not a call
        // to the selection's setter.
        click(at: centre(clouds), in: window)
        settle(0.4)
        if settings.lyricsStyle != .clouds {
            // Inactive windows eat the first click to activate, the way any
            // Mac window does; the check activates and clicks again.
            activate(window)
            let fresh = CheckFrames.regions["style-clouds"] ?? clouds
            click(at: centre(fresh), in: window)
            settle(0.4)
        }
        expect(
            "clicking the Clouds card selects the style",
            settings.lyricsStyle == .clouds,
            "got \(settings.lyricsStyle.rawValue)"
        )

        guard let cloudsShot = windowBitmap(window),
              let cloudPreview = CheckFrames.regions["lyrics-preview"] else {
            fail("the Dashboard window could not be captured after the click")
            return
        }
        let previewAfter = averageColor(cloudsShot, of: cloudPreview, in: window)
        expect(
            "the preview repaints for the new style",
            previewAfter.map { distance(previewBefore, $0) > 0.02 } ?? false,
            "before \(previewBefore), after \(String(describing: previewAfter))"
        )
        expect(
            "the Clouds preview keeps its dark stage",
            previewAfter.map { luminance($0) < 0.3 } ?? false,
            "\(String(describing: previewAfter))"
        )

        // The Clouds row's own new option, clicked the same way.
        guard let sky = CheckFrames.regions["clouds-background-sky"] else {
            fail("the Clouds row has no sky background")
            return
        }
        expect(
            "the Clouds row offers Black, White and Sky",
            CheckFrames.regions["clouds-background-black"] != nil
                && CheckFrames.regions["clouds-background-white"] != nil
        )
        // Without scrolling: the row — label, the three stages and the
        // desktop toggle — has to be on the page the window opens on, which
        // is where a listener looks for the sky. The row reports its own
        // frame, so a clipped toggle cannot hide behind a visible pill.
        // The row only exists once Clouds is selected, so the size is pinned
        // again here: if choosing Clouds grew the window, the fold would
        // otherwise be proven at a size the pin above never saw.
        let foldedSize = window.contentLayoutRect.size
        expect(
            "the Dashboard is still at its default 940 × 788 when the fold is measured",
            abs(foldedSize.width - 940) < 1 && abs(foldedSize.height - 788) < 1,
            "\(foldedSize)"
        )
        let visible = window.convertToScreen(window.contentLayoutRect)
        guard let row = CheckFrames.regions["clouds-background-row"] else {
            fail("the Background row never reported its frame")
            return
        }
        expect(
            "the whole Background row sits above the fold at the default size",
            visible.contains(row),
            "row \(row), visible \(visible)"
        )
        expect(
            "the Sky pill is inside the row and the window",
            row.contains(sky) && visible.contains(sky),
            "sky \(sky), row \(row), visible \(visible)"
        )
        click(at: centre(sky), in: window)
        settle(0.4)
        expect(
            "clicking Sky keeps the Clouds style",
            settings.lyricsStyle == .clouds,
            "got \(settings.lyricsStyle.rawValue)"
        )
        expect(
            "clicking Sky turns the sky background on",
            settings.cloudsBackdrop == .sky,
            "got \(settings.cloudsBackdrop.rawValue)"
        )

        guard let skyShot = windowBitmap(window),
              let skyPreview = CheckFrames.regions["lyrics-preview"] else {
            fail("the Dashboard window could not be captured on the sky")
            return
        }
        let previewSky = averageColor(skyShot, of: skyPreview, in: window)
        expect(
            "the preview paints the sky behind Clouds",
            previewSky.map { $0.blue > 0.45 && $0.blue > $0.red + 0.12 } ?? false,
            "\(String(describing: previewSky))"
        )

        // Back to the black stage through the row, so the sky is a choice
        // rather than a one-way trip.
        guard let black = CheckFrames.regions["clouds-background-black"] else {
            fail("the Clouds row lost its Black stage")
            return
        }
        click(at: centre(black), in: window)
        settle(0.4)
        expect(
            "clicking Black leaves the sky and writes the lyric theme",
            settings.cloudsBackdrop == .theme && settings.lyricsTheme == .black,
            "backdrop \(settings.cloudsBackdrop.rawValue), theme \(settings.lyricsTheme.rawValue)"
        )
        guard let themedShot = windowBitmap(window),
              let themedPreview = CheckFrames.regions["lyrics-preview"] else {
            fail("the Dashboard window could not be captured after Black")
            return
        }
        let previewThemed = averageColor(themedShot, of: themedPreview, in: window)
        expect(
            "the preview leaves the sky with the black stage",
            previewThemed.map { luminance($0) < 0.3 } ?? false,
            "\(String(describing: previewThemed))"
        )

        // The Arcade card selects a full cabinet, not a stage. Its click has to
        // select the style, and the pane has to show the fixed screen row and a
        // dark preview in the same default window.
        guard let arcade = CheckFrames.regions["style-arcade"] else {
            fail("the Arcade card never reported its frame")
            return
        }
        click(at: centre(arcade), in: window)
        settle(0.4)
        if settings.lyricsStyle != .arcade {
            activate(window)
            let fresh = CheckFrames.regions["style-arcade"] ?? arcade
            click(at: centre(fresh), in: window)
            settle(0.4)
        }
        expect(
            "clicking the Arcade card selects the style",
            settings.lyricsStyle == .arcade,
            "got \(settings.lyricsStyle.rawValue)"
        )

        let arcadeSize = window.contentLayoutRect.size
        expect(
            "the Dashboard is still at its default 940 × 788 on Arcade",
            abs(arcadeSize.width - 940) < 1 && abs(arcadeSize.height - 788) < 1,
            "\(arcadeSize)"
        )
        let arcadeVisible = window.convertToScreen(window.contentLayoutRect)
        guard let arcadeRow = CheckFrames.regions["arcade-background-row"],
              let arcadeScreen = CheckFrames.regions["arcade-background-screen"] else {
            fail("the Arcade background row never reported its frame")
            return
        }
        expect(
            "the whole Arcade background row sits above the fold",
            arcadeVisible.contains(arcadeRow),
            "row \(arcadeRow), visible \(arcadeVisible)"
        )
        expect(
            "the Arcade screen label sits inside the row and the window",
            arcadeRow.contains(arcadeScreen) && arcadeVisible.contains(arcadeScreen),
            "tag \(arcadeScreen), row \(arcadeRow), visible \(arcadeVisible)"
        )
        guard let arcadeShot = windowBitmap(window),
              let arcadePreview = CheckFrames.regions["lyrics-preview"],
              let arcadeAverage = averageColor(arcadeShot, of: arcadePreview, in: window) else {
            fail("the Dashboard window could not be captured on Arcade")
            return
        }
        expect(
            "the Arcade preview paints its dark cabinet",
            luminance(arcadeAverage) < 0.25,
            "\(arcadeAverage)"
        )
    }

    /// The Desktop page's Album art row: its five pills sit above the fold and
    /// clicking Cover, Blur, Custom and Vinyl writes the album art to the
    /// settings, while Off turns it off again. Choosing Custom shows the blur
    /// slider. It sits beside the lyrics switch so art can stay on with the
    /// words off.
    @MainActor
    static func checkAlbumBackdropUI() {
        let settings = AppSettings.shared
        let previousAlbum = settings.albumArtMode
        let previousAlbumBlur = settings.albumBlur
        let previousDesktopLyrics = settings.showLyricsOnDesktop
        defer {
            settings.albumArtMode = previousAlbum
            settings.albumBlur = previousAlbumBlur
            settings.showLyricsOnDesktop = previousDesktopLyrics
        }
        settings.albumArtMode = .off
        settings.showLyricsOnDesktop = true
        settings.dashboardVisible = false
        CheckFrames.regions = [:]
        let previousPolicy = NSApp.activationPolicy()
        defer {
            if NSApp.activationPolicy() != previousPolicy {
                NSApp.setActivationPolicy(previousPolicy)
            }
        }

        setenv("NP_DASHBOARD_PANE", Pane.desktop.rawValue, 1)
        defer { unsetenv("NP_DASHBOARD_PANE") }

        let controller = DashboardWindowController(
            player: NowPlayingService(),
            lyrics: LyricsService(),
            settings: settings,
            api: APIClient(settings: settings)
        )
        guard let window = controller.window else {
            fail("the dashboard window is missing for the album art check")
            return
        }
        window.orderFrontRegardless()
        window.contentView?.layoutSubtreeIfNeeded()
        defer {
            settings.dashboardVisible = false
            window.orderOut(nil)
        }
        settle(0.8)
        settings.dashboardVisible = false
        settle(0.2)

        let visible = window.convertToScreen(window.contentLayoutRect)
        guard let row = CheckFrames.regions["album-art-row"] else {
            fail("the Album art row never reported its frame")
            return
        }
        expect(
            "the Album art row sits above the fold",
            visible.contains(row),
            "row \(row), visible \(visible)"
        )
        for choice in AlbumArtMode.allCases {
            let pill = CheckFrames.regions["album-art-\(choice.rawValue)"]
            expect(
                "the Album art row offers \(choice.title)",
                pill.map { row.contains($0) && visible.contains($0) } ?? false,
                "pill \(String(describing: pill)), row \(row)"
            )
        }

        func clickPill(_ choice: AlbumArtMode) {
            guard let pill = CheckFrames.regions["album-art-\(choice.rawValue)"] else {
                fail("the \(choice.title) album art pill disappeared")
                return
            }
            click(at: centre(pill), in: window)
            settle(0.4)
            if settings.albumArtMode != choice {
                activate(window)
                let fresh = CheckFrames.regions["album-art-\(choice.rawValue)"] ?? pill
                click(at: centre(fresh), in: window)
                settle(0.4)
            }
        }

        for choice in [AlbumArtMode.cover, .blur, .custom, .vinyl] {
            clickPill(choice)
            expect(
                "clicking \(choice.title) turns the album art on",
                settings.albumArtMode == choice,
                "got \(settings.albumBackground?.rawValue ?? "off")"
            )
            if choice == .custom {
                let slider = CheckFrames.regions["album-art-blur"]
                let customRow = CheckFrames.regions["album-art-row"] ?? row
                expect(
                    "choosing Custom shows the blur slider above the fold",
                    slider.map { customRow.contains($0) && visible.contains($0) } ?? false,
                    "slider \(String(describing: slider)), row \(customRow)"
                )
            }
        }
        expect(
            "the lyric switch is separate from the album art",
            settings.showLyricsOnDesktop
        )
        clickPill(.off)
        expect(
            "clicking Off turns the album art off",
            settings.albumBackground == nil && settings.albumArtMode == .off,
            "got \(settings.albumBackground?.rawValue ?? "off")"
        )
    }

    // MARK: - The window

    /// Brings the check's window forward so its first click is a press rather
    /// than the activation click every Mac window takes.
    @MainActor
    private static func activate(_ window: NSWindow) {
        if NSApp.activationPolicy() == .prohibited {
            NSApp.setActivationPolicy(.accessory)
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        settle(0.3)
    }

    private static func centre(_ frame: CGRect) -> CGPoint {
        CGPoint(x: frame.midX, y: frame.midY)
    }

    /// A real press: mouse down and mouse up through the window's own event
    /// dispatch, at a point in the window's coordinates.
    @MainActor
    private static func click(at screenPoint: CGPoint, in window: NSWindow) {
        let point = window.convertPoint(fromScreen: NSPoint(x: screenPoint.x, y: screenPoint.y))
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

    // MARK: - Pixels

    /// The whole window as a bitmap, cached from its own display.
    @MainActor
    private static func windowBitmap(_ window: NSWindow) -> NSBitmapImageRep? {
        guard let view = window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep
    }

    private struct RGB {
        let red: Double
        let green: Double
        let blue: Double
    }

    /// The average colour of a rectangle of the window, taken from a grid of
    /// samples. The rectangle is the one the preview itself reported, so the
    /// samples cannot drift onto the caption or the picker.
    @MainActor
    private static func averageColor(
        _ rep: NSBitmapImageRep,
        of screenRect: CGRect,
        in window: NSWindow
    ) -> RGB? {
        guard let content = window.contentView else { return nil }
        // A cached SwiftUI window's rows run in the hosting view's own
        // direction: the host is flipped, so row zero is the top of the view.
        let topDown = content.isFlipped
        let inView = content.convert(window.convertFromScreen(screenRect), from: nil)
        let top = content.isFlipped
            ? inView
            : CGRect(
                x: inView.minX,
                y: content.bounds.height - inView.maxY,
                width: inView.width,
                height: inView.height
            )
        let scaleX = CGFloat(rep.pixelsWide) / max(content.bounds.width, 1)
        let scaleY = CGFloat(rep.pixelsHigh) / max(content.bounds.height, 1)
        var red = 0.0
        var green = 0.0
        var blue = 0.0
        var samples = 0.0
        for row in 0..<8 {
            for column in 0..<12 {
                let x = top.minX + top.width * (CGFloat(column) + 0.5) / 12
                let y = top.minY + top.height * (CGFloat(row) + 0.5) / 8
                let pixelX = min(max(Int(x * scaleX), 0), rep.pixelsWide - 1)
                let rawY = Int(y * scaleY)
                let pixelY = topDown
                    ? rawY
                    : rep.pixelsHigh - 1 - rawY
                guard pixelY >= 0, pixelY < rep.pixelsHigh,
                      let color = rep.colorAt(x: pixelX, y: pixelY)?.usingColorSpace(.sRGB) else {
                    continue
                }
                red += color.redComponent
                green += color.greenComponent
                blue += color.blueComponent
                samples += 1
            }
        }
        guard samples > 0 else { return nil }
        return RGB(red: red / samples, green: green / samples, blue: blue / samples)
    }

    private static func distance(_ a: RGB, _ b: RGB) -> Double {
        abs(a.red - b.red) + abs(a.green - b.green) + abs(a.blue - b.blue)
    }

    private static func luminance(_ color: RGB) -> Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.red)
            + 0.7152 * linear(color.green)
            + 0.0722 * linear(color.blue)
    }

    /// Lets SwiftUI lay out, draw and report the frames the check clicks at.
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
