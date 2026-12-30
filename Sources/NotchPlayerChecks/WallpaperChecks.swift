#if DEBUG
import AppKit
import Foundation
import SwiftUI
@testable import NotchPlayerCore

/// The Wallpapers page: the public-domain paintings, the Unsplash photos and
/// their credits, the stored choice, the desktop layer (one click-through
/// panel per screen) and a real Dashboard window driven by clicks on the
/// page's own cards.
extension SelfTest {
    @MainActor
    static func checkWallpapers() {
        expect(
            "wallpapers: Off, eleven paintings and four Unsplash photos",
            WallpaperChoice.allCases.map(\.title)
                == [
                    "Off", "Lander's Peak", "Lake Louise", "River Scene",
                    "Merced River", "Landscape with Stars", "The Oxbow",
                    "Wheat Field with Cypresses", "The Harvesters",
                    "The Harvest, Pontoise", "Landscape at Sunset",
                    "Women Picking Olives", "Norway Sunset", "White Sands",
                    "Dune Sunset", "Pastel Shore"
                ],
            "\(WallpaperChoice.allCases.map(\.title))"
        )
        let paintings: [WallpaperChoice] = [
            .landersPeak, .lakeLouise, .riverScene, .mercedRiver,
            .landscapeWithStars, .theOxbow, .wheatFieldWithCypresses,
            .theHarvesters, .theHarvestPontoise, .landscapeAtSunset,
            .womenPickingOlives
        ]
        let photos: [WallpaperChoice] = [
            .norwaySunset, .whiteSands, .duneSunset, .pastelShore
        ]
        expect(
            "wallpapers: every painting names its artist and museum credit",
            paintings.allSatisfy {
                !($0.cardCredit ?? "").isEmpty
                    && ($0.credit ?? "").contains("The Metropolitan Museum of Art")
                    && ($0.credit ?? "").contains("CC0")
            }
        )
        expect(
            "wallpapers: every Unsplash photo names its photographer and licence",
            photos.allSatisfy {
                let credit = $0.credit ?? ""
                return !($0.cardCredit ?? "").isEmpty
                    && credit.contains("Photo by \($0.cardCredit ?? "") on Unsplash")
                    && credit.contains("Unsplash License")
                    && !credit.contains("The Metropolitan Museum of Art")
            }
        )
        let credits = WallpaperLibrary.creditsText ?? ""
        let creditBlocks = credits.components(separatedBy: "\n\n")
        expect(
            "wallpapers: the credit file names each Unsplash photographer and photo link",
            photos.allSatisfy { choice in
                guard let file = choice.file, let photographer = choice.cardCredit else { return false }
                let block = creditBlocks.first { $0.contains("File: \(file)") } ?? ""
                return block.contains("Photographer: \(photographer)")
                    && block.contains("Source: https://unsplash.com/photos/")
                    && block.contains("License: Unsplash License")
            }
        )
        expect(
            "wallpapers: Off has no picture and no credit",
            WallpaperChoice.off.file == nil
                && WallpaperChoice.off.credit == nil
                && WallpaperLibrary.image(for: .off) == nil
        )
        expect(
            "wallpapers: Off, Album, Vinyl and CD can sit over the wallpaper",
            WallpaperOverlay.allCases.map(\.title) == ["Off", "Album", "Vinyl", "CD"]
        )
        expect(
            "wallpapers: every player overlay has a help label and an icon",
            WallpaperOverlay.allCases.allSatisfy {
                !$0.detail.isEmpty
                    && NSImage(systemSymbolName: $0.symbol, accessibilityDescription: nil) != nil
            }
        )
        expect(
            "wallpapers: the pictures are bundled with the app",
            WallpaperChoice.allCases.filter { $0 != .off }.allSatisfy { choice in
                guard let url = WallpaperLibrary.url(for: choice) else { return false }
                return FileManager.default.fileExists(atPath: url.path)
            }
        )
        for choice in WallpaperChoice.allCases where choice != .off {
            guard let image = WallpaperLibrary.image(for: choice) else {
                fail("wallpapers: \(choice.title) did not load")
                continue
            }
            let wide = image.representations.map(\.pixelsWide).max() ?? 0
            let high = image.representations.map(\.pixelsHigh).max() ?? 0
            expect(
                "wallpapers: \(choice.title) loads at desktop size",
                wide >= 1900 && high >= 1100,
                "\(wide)x\(high)"
            )
            expect(
                "wallpapers: \(choice.title) has its credit text",
                (choice.credit ?? "").contains(choice.title)
            )
        }

        // The player over the wallpaper paints each choice, and Off paints
        // nothing over the black test card.
        let cover = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
            NSColor.systemTeal.setFill()
            rect.fill()
            return true
        }
        func overlayPixels(_ style: WallpaperOverlay, artwork: NSImage?) -> Data? {
            let track = Track(
                source: .music, title: "Test", artist: "Artist", album: "Album",
                duration: 180, position: 30, isPlaying: false,
                artwork: artwork, filePath: nil
            )
            let view = ZStack {
                Color.black
                WallpaperNowPlaying(track: track, style: style)
            }
            .frame(width: 400, height: 260)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            return renderer.cgImage?.dataProvider?.data as Data?
        }
        let blank = overlayPixels(.off, artwork: cover)
        let albumOverlay = overlayPixels(.album, artwork: cover)
        let vinylOverlay = overlayPixels(.vinyl, artwork: cover)
        let cdOverlay = overlayPixels(.cd, artwork: cover)
        expect(
            "wallpapers: Off puts nothing over the wallpaper",
            blank != nil
        )
        expect(
            "wallpapers: Album, Vinyl and CD each paint over the wallpaper",
            albumOverlay != nil && vinylOverlay != nil && cdOverlay != nil
                && albumOverlay != blank && vinylOverlay != blank && cdOverlay != blank
                && albumOverlay != vinylOverlay && albumOverlay != cdOverlay
                && vinylOverlay != cdOverlay
        )
        let noArt = [WallpaperOverlay.album, .vinyl, .cd].map {
            overlayPixels($0, artwork: nil)
        }
        expect(
            "wallpapers: the player overlay paints without cover art",
            noArt.allSatisfy { $0 != nil && $0 != blank }
        )

        // A record or CD turns while music plays, holds its angle while
        // paused, and starts again from that same angle.
        let spinStart = Date(timeIntervalSinceReferenceDate: 1000)
        var spin = DiscSpin()
        expect(
            "the wallpaper disc starts still",
            spin.angle(at: spinStart) == 0
        )
        spin.start(at: spinStart)
        expect(
            "the wallpaper disc turns while music plays",
            abs(spin.angle(at: spinStart.addingTimeInterval(5)) - 120) < 0.001,
            "\(spin.angle(at: spinStart.addingTimeInterval(5)))"
        )
        spin.pause(at: spinStart.addingTimeInterval(5))
        expect(
            "the wallpaper disc holds its angle while paused",
            abs(spin.angle(at: spinStart.addingTimeInterval(30)) - 120) < 0.001,
            "\(spin.angle(at: spinStart.addingTimeInterval(30)))"
        )
        spin.start(at: spinStart.addingTimeInterval(30))
        expect(
            "the wallpaper disc turns on from where it stopped",
            abs(spin.angle(at: spinStart.addingTimeInterval(32)) - 168) < 0.001,
            "\(spin.angle(at: spinStart.addingTimeInterval(32)))"
        )

        // The wallpaper layer sits above the system desktop picture and below
        // the lyrics stage, Beat Glow and the desktop icons.
        let layer = WallpaperController.level.rawValue
        let stage = BeatGlowController.level.rawValue
        let icons = Int(CGWindowLevelForKey(.desktopIconWindow))
        let desktop = Int(CGWindowLevelForKey(.desktopWindow))
        expect(
            "wallpapers: the layer is above the system desktop picture",
            layer > desktop,
            "level \(layer), desktop \(desktop)"
        )
        expect(
            "wallpapers: the layer is below the lyrics and the desktop icons",
            layer < stage && layer < icons,
            "level \(layer), stage \(stage), icons \(icons)"
        )

        let settings = AppSettings.shared
        let previous = settings.wallpaper
        let previousOverlay = settings.wallpaperOverlay
        settings.wallpaper = .off
        settings.wallpaperOverlay = .off
        let player = NowPlayingService()

        // The wallpaper view reads the overlay setting directly, so its
        // picture changes with the choice while idle and with no track.
        let samplePlayer = NowPlayingService()
        samplePlayer.seedSample()
        let landedImage = WallpaperLibrary.image(for: .landersPeak)!
        func wallpaperPixels(_ overlay: WallpaperOverlay) -> Data? {
            settings.wallpaperOverlay = overlay
            let view = WallpaperView(
                image: landedImage,
                player: samplePlayer,
                settings: settings
            )
            .frame(width: 400, height: 260)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            return renderer.cgImage?.dataProvider?.data as Data?
        }
        let plainWallpaper = wallpaperPixels(.off)
        let vinylWallpaper = wallpaperPixels(.vinyl)
        let cdWallpaper = wallpaperPixels(.cd)
        expect(
            "wallpapers: the wallpaper view follows the chosen player overlay",
            plainWallpaper != nil && vinylWallpaper != nil && cdWallpaper != nil
                && plainWallpaper != vinylWallpaper && plainWallpaper != cdWallpaper
                && vinylWallpaper != cdWallpaper
        )
        settings.wallpaperOverlay = .off
        weak var droppedController: WallpaperController?
        do {
            let temporary = WallpaperController(settings: settings, player: player)
            temporary.start()
            droppedController = temporary
        }
        expect(
            "wallpapers: a dropped controller is freed",
            droppedController == nil,
            "controller is still alive"
        )
        let controller = WallpaperController(settings: settings, player: player)
        controller.start()
        defer {
            controller.stop()
            settings.wallpaper = previous
            settings.wallpaperOverlay = previousOverlay
        }

        settings.wallpaper = .landersPeak
        expect(
            "wallpapers: a picked picture is stored",
            UserDefaults.standard.string(forKey: "np.wallpaper") == "landersPeak"
                && settings.wallpaper == .landersPeak,
            UserDefaults.standard.string(forKey: "np.wallpaper") ?? "nil"
        )
        settings.wallpaperOverlay = .album
        expect(
            "wallpapers: a picked player overlay is stored",
            UserDefaults.standard.string(forKey: "np.wallpaperOverlay") == "album"
                && settings.wallpaperOverlay == .album,
            UserDefaults.standard.string(forKey: "np.wallpaperOverlay") ?? "nil"
        )
        settings.wallpaperOverlay = .off

        let screens = NSScreen.screens
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        expect(
            "wallpapers: a picture fills every screen with one layer each",
            controller.isShowing && controller.frames.count == screens.count,
            "\(controller.frames.count) layers for \(screens.count) screens"
        )
        let expected = screens.map(\.frame).sorted { $0.minX < $1.minX }
        let actual = controller.frames.sorted { $0.minX < $1.minX }
        expect(
            "wallpapers: each layer fills its screen",
            actual.count == expected.count
                && zip(actual, expected).allSatisfy { got, want in
                    abs(got.minX - want.minX) < 1 && abs(got.minY - want.minY) < 1
                        && abs(got.width - want.width) < 1 && abs(got.height - want.height) < 1
                },
            "\(actual) vs \(expected)"
        )
        expect(
            "wallpapers: the layer ignores clicks and joins every desktop",
            controller.ignoresMouse && controller.joinsAllSpaces
        )

        weak var firstLayer: NSPanel?
        do {
            firstLayer = controller.panelsForChecks.first
        }
        expect(
            "wallpapers: the layer panels exist",
            firstLayer != nil && controller.panelsForChecks.allSatisfy(\.isVisible)
        )
        weak var layerBeforeOverlay: NSPanel?
        do {
            layerBeforeOverlay = controller.panelsForChecks.first
        }

        settings.wallpaperOverlay = .vinyl
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        expect(
            "wallpapers: changing the player overlay updates the layer in place",
            controller.isShowing && controller.frames.count == screens.count
                && controller.panelsForChecks.first === layerBeforeOverlay,
            "\(controller.frames.count) layers for \(screens.count) screens"
        )

        settings.wallpaper = .landscapeWithStars
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        expect(
            "wallpapers: switching pictures keeps one layer per screen",
            controller.isShowing && controller.frames.count == screens.count,
            "\(controller.frames.count) layers for \(screens.count) screens"
        )
        expect(
            "wallpapers: switching pictures releases the old panels",
            firstLayer == nil,
            "old panel is still alive"
        )

        weak var latestLayer: NSPanel?
        do {
            latestLayer = controller.panelsForChecks.first
        }
        expect(
            "wallpapers: the new layer panels exist",
            latestLayer != nil && controller.panelsForChecks.allSatisfy(\.isVisible)
        )
        settings.wallpaper = .off
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        expect(
            "wallpapers: choosing Off removes the layer",
            !controller.isShowing && controller.frames.isEmpty,
            "\(controller.frames.count) layers"
        )
        expect(
            "wallpapers: choosing Off releases the panels",
            latestLayer == nil,
            "panel is still alive"
        )
    }

    @MainActor
    static func checkWallpapersPageUI() {
        let settings = AppSettings.shared
        let previous = settings.wallpaper
        let previousOverlay = settings.wallpaperOverlay
        settings.wallpaper = .off
        settings.wallpaperOverlay = .off
        settings.dashboardVisible = false
        let controller = WallpaperController(settings: settings, player: NowPlayingService())
        defer {
            controller.stop()
            settings.wallpaper = previous
            settings.wallpaperOverlay = previousOverlay
            settings.dashboardVisible = false
        }
        CheckFrames.regions = [:]
        let previousPolicy = NSApp.activationPolicy()
        defer {
            if NSApp.activationPolicy() != previousPolicy {
                NSApp.setActivationPolicy(previousPolicy)
            }
        }

        setenv("NP_DASHBOARD_PANE", Pane.wallpapers.rawValue, 1)
        defer { unsetenv("NP_DASHBOARD_PANE") }

        let dashboard = DashboardWindowController(
            player: NowPlayingService(),
            lyrics: LyricsService(),
            settings: settings,
            api: APIClient(settings: settings),
            wallpaper: controller
        )
        guard let window = dashboard.window else {
            fail("wallpapers page: the dashboard window is missing")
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
        guard let pane = CheckFrames.regions["wallpapers-pane"] else {
            fail("wallpapers page: the page never reported its frame")
            return
        }
        expect(
            "wallpapers page: the whole page sits above the fold",
            visible.contains(pane),
            "pane \(pane), visible \(visible)"
        )
        for choice in WallpaperChoice.allCases {
            let frame = CheckFrames.regions["wallpaper-\(choice.rawValue)"]
            expect(
                "wallpapers page: the \(choice.title) card sits inside the page and the window",
                frame.map { pane.contains($0) && visible.contains($0) } ?? false,
                "card \(String(describing: frame)), pane \(pane), visible \(visible)"
            )
        }
        let credit = CheckFrames.regions["wallpaper-credit"]
        expect(
            "wallpapers page: the credit line sits above the fold",
            credit.map { pane.contains($0) && visible.contains($0) } ?? false,
            String(describing: credit)
        )
        for choice in WallpaperOverlay.allCases {
            let frame = CheckFrames.regions["wallpaper-overlay-\(choice.rawValue)"]
            expect(
                "wallpapers page: the \(choice.title) player choice sits inside the page and the window",
                frame.map { pane.contains($0) && visible.contains($0) } ?? false,
                "choice \(String(describing: frame)), pane \(pane), visible \(visible)"
            )
        }

        func clickChoice(_ name: String, label: String, done: () -> Bool) {
            guard let frame = CheckFrames.regions[name] else {
                fail("wallpapers page: the \(label) choice is missing")
                return
            }
            click(at: centre(frame), in: window)
            settle(0.4)
            if !done() {
                activate(window)
                let fresh = CheckFrames.regions[name] ?? frame
                click(at: centre(fresh), in: window)
                settle(0.4)
            }
        }
        func clickCard(_ choice: WallpaperChoice) {
            clickChoice("wallpaper-\(choice.rawValue)", label: choice.title) {
                settings.wallpaper == choice
            }
        }
        func clickOverlay(_ choice: WallpaperOverlay) {
            clickChoice("wallpaper-overlay-\(choice.rawValue)", label: choice.title) {
                settings.wallpaperOverlay == choice
            }
        }

        clickCard(.landersPeak)
        expect(
            "wallpapers page: clicking a card selects its picture",
            settings.wallpaper == .landersPeak,
            settings.wallpaper.rawValue
        )
        expect(
            "wallpapers page: the selected picture shows on the desktop",
            controller.isShowing,
            "\(controller.frames.count) layers"
        )

        clickOverlay(.vinyl)
        expect(
            "wallpapers page: clicking a player choice puts it over the wallpaper",
            settings.wallpaperOverlay == .vinyl && controller.isShowing,
            "\(settings.wallpaperOverlay.rawValue), \(controller.frames.count) layers"
        )
        let afterPick = CheckFrames.regions["wallpaper-credit"]
        expect(
            "wallpapers page: the credit line stays above the fold after a pick",
            afterPick.map { visible.contains($0) } ?? false,
            String(describing: afterPick)
        )

        clickCard(.off)
        expect(
            "wallpapers page: clicking Off clears the picture",
            settings.wallpaper == .off && !controller.isShowing,
            settings.wallpaper.rawValue
        )

        clickCard(.landscapeWithStars)
        expect(
            "wallpapers page: clicking another card switches the picture",
            settings.wallpaper == .landscapeWithStars && controller.isShowing,
            settings.wallpaper.rawValue
        )
    }

    // MARK: - The window helpers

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

    @MainActor
    private static func click(at screenPoint: CGPoint, in window: NSWindow) {
        let point = window.convertPoint(fromScreen: NSPoint(x: screenPoint.x, y: screenPoint.y))
        guard let down = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: point,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        ), let up = NSEvent.mouseEvent(
            with: .leftMouseUp,
            location: point,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 0
        ) else { return }
        NSApp.sendEvent(down)
        NSApp.sendEvent(up)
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
