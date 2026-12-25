#if DEBUG
import AppKit
import CoreText
import Foundation
import SwiftUI
@testable import NotchPlayerCore

/// Arcade is a full cabinet now, not a face on the black, white or sky paper.
/// These checks pin the 8-bit face, the theme-independent screen, its neon grid
/// and scanlines, and the card that carries them at island size.
extension SelfTest {
    @MainActor
    static func checkArcadeScreen() {
        checkArcadeFace()
        checkArcadeLook()
        checkArcadePixels()
    }

    // MARK: - Face

    @MainActor
    private static func checkArcadeFace() {
        guard let face = AppTypography.arcadeNSFont(16) else {
            fail("arcade screen: Press Start 2P did not resolve")
            return
        }
        expect(
            "arcade screen: Press Start 2P keeps its family name",
            face.familyName == "Press Start 2P",
            "got \(face.familyName ?? "nil")"
        )
        let narrow = ("IIII" as NSString).size(withAttributes: [.font: face]).width
        let wide = ("MMMM" as NSString).size(withAttributes: [.font: face]).width
        expect(
            "arcade screen: the 8-bit face is fixed width",
            abs(narrow - wide) < 0.01,
            "\(narrow) vs \(wide)"
        )
        let latin = "ÁÉÍÓÚÜÑÇ"
        let covered = latin.unicodeScalars.allSatisfy { scalar in
            var character = UniChar(scalar.value)
            var glyph = CGGlyph(0)
            return CTFontGetGlyphsForCharacters(face as CTFont, &character, &glyph, 1)
        }
        expect("arcade screen: the pixel face covers accented Latin", covered)
        expect(
            "arcade screen: Clouds and Arcade keep different faces",
            AppTypography.cloudNSFont(16)?.fontName != face.fontName
        )
    }

    // MARK: - Look

    @MainActor
    private static func checkArcadeLook() {
        let dark = LyricsLook(
            style: .arcade, theme: .black, backdrop: .noir, track: nil
        )
        let light = LyricsLook(
            style: .arcade, theme: .white, backdrop: .noir, track: nil
        )
        expect("arcade screen: the look is an arcade look", dark.arcade && light.arcade)
        expect("arcade screen: Arcade has no Clouds sky", dark.clouds == nil)
        expect("arcade screen: Arcade ignores the Clouds sky", !LyricsStyle.arcade.usesSky)
        expect("arcade screen: Clouds keeps its sky", LyricsStyle.clouds.usesSky)
        expect(
            "arcade screen: the look's base is the cabinet",
            close(rgb(dark.flatBackground), rgb(ArcadePalette.base))
                && close(rgb(light.flatBackground), rgb(ArcadePalette.base)),
            "dark \(rgb(dark.flatBackground)), light \(rgb(light.flatBackground))"
        )
        expect(
            "arcade screen: the look's ink is white on either theme",
            close(rgb(dark.ink), (1, 1, 1)) && close(rgb(light.ink), (1, 1, 1))
        )
        expect(
            "arcade screen: Default is the coin-yellow accent on either theme",
            close(rgb(dark.colors.accent), rgb(ArcadePalette.accent))
                && close(rgb(light.colors.accent), rgb(ArcadePalette.accent)),
            "dark \(rgb(dark.colors.accent)), light \(rgb(light.colors.accent))"
        )
        let redOnDark = rgb(LyricAccent.red.resolved(style: .arcade, theme: .black, album: .black))
        let redOnLight = rgb(LyricAccent.red.resolved(style: .arcade, theme: .white, album: .black))
        expect(
            "arcade screen: presets stay bright on the cabinet",
            close(redOnDark, redOnLight),
            "\(redOnDark) vs \(redOnLight)"
        )
    }

    // MARK: - Pixels

    @MainActor
    private static func checkArcadePixels() {
        let size = CGSize(width: 640, height: 190)
        let sizeLook = LyricsLook(
            style: .arcade, theme: .white, backdrop: .noir, track: nil
        )
        let screenView = LyricsCanvas(
            lines: DemoLyrics.lines,
            style: .arcade,
            theme: .white,
            colors: sizeLook.colors,
            position: { _ in 4.2 },
            paused: true
        )
        .frame(width: size.width, height: size.height)
        .background(ArcadeScreen())

        guard let bitmap = renderBitmap(screenView, scale: 2) else {
            fail("arcade screen: the stage render is empty")
            return
        }
        let width = bitmap.pixelsWide
        let height = bitmap.pixelsHigh

        guard let topLeft = color(bitmap, x: 6, y: 6),
              let topRight = color(bitmap, x: width - 7, y: 6) else {
            fail("arcade screen: the stage has no corners")
            return
        }
        expect(
            "arcade screen: the white theme still sits on a dark cabinet",
            luminance(topLeft) < 0.15 && luminance(topRight) < 0.15,
            "\(topLeft), \(topRight)"
        )
        expect(
            "arcade screen: the cabinet is blue-black, not a flat grey",
            topLeft.blue > topLeft.red && topLeft.blue > 0.02,
            "\(topLeft)"
        )

        // The neon floor only starts at the horizon, and the letter band above
        // it stays quiet. Sampling the lower half proves the grid is drawn.
        var magenta = 0
        var cyan = 0
        for y in stride(from: Int(Double(height) * 0.68), to: height - 2, by: 2) {
            for x in stride(from: 2, to: width - 2, by: 2) {
                guard let pixel = color(bitmap, x: x, y: y) else { continue }
                // The floor's vignette darkens the lines, so the test looks
                // for their hue rather than a bright fixed value. Magenta needs
                // more blue than green; the gold word cannot pass that.
                if pixel.red > 0.18 && pixel.blue > pixel.green + 0.02
                    && pixel.red > pixel.green + 0.04 {
                    magenta += 1
                }
                if pixel.green > 0.40 && pixel.blue > 0.45
                    && pixel.green > pixel.red + 0.10 && pixel.blue > pixel.red + 0.12 {
                    cyan += 1
                }
            }
        }
        expect(
            "arcade screen: a neon perspective grid fills the floor",
            magenta + cyan > 100,
            "\(magenta) magenta, \(cyan) cyan samples"
        )
        expect(
            "arcade screen: both grid inks are present",
            magenta > 10 && cyan > 10,
            "\(magenta) magenta, \(cyan) cyan samples"
        )

        // Scanlines are one-point dark rows every three points. Average the
        // left quarter of each row so stars cannot pass for the pattern. The
        // check samples above the grid, where only the screen pattern varies.
        var scanEdges = 0
        var previous: Double?
        for y in stride(from: 8, to: Int(Double(height) * 0.44), by: 1) {
            var sum = 0.0
            var count = 0
            for x in stride(from: Int(Double(width) * 0.05), to: Int(Double(width) * 0.22), by: 8) {
                guard let pixel = color(bitmap, x: x, y: y) else { continue }
                sum += luminance(pixel)
                count += 1
            }
            guard count > 0 else { continue }
            let value = sum / Double(count)
            if let previous, abs(previous - value) > 0.018 { scanEdges += 1 }
            previous = value
        }
        expect(
            "arcade screen: CRT scanlines cross the upper screen",
            scanEdges > 18,
            "\(scanEdges) dark edges"
        )

        // The words are white pixel blocks; the singing word is coin yellow.
        var white = 0
        var gold = 0
        for y in stride(from: Int(Double(height) * 0.18), to: Int(Double(height) * 0.82), by: 2) {
            for x in stride(from: 2, to: width - 2, by: 2) {
                guard let pixel = color(bitmap, x: x, y: y) else { continue }
                if pixel.red > 0.86 && pixel.green > 0.86 && pixel.blue > 0.86 { white += 1 }
                if pixel.red > 0.78 && pixel.green > 0.60 && pixel.blue < 0.55 { gold += 1 }
            }
        }
        expect(
            "arcade screen: the pixel line is white across the cabinet",
            white > 100,
            "\(white) white samples"
        )
        expect(
            "arcade screen: the active word is coin yellow",
            gold > 10,
            "\(gold) gold samples"
        )

        // The full-size cabinet adds the marquee, the control panel and the
        // striped sun. Render it on its own so the pieces can be measured.
        let fullSize = CGSize(width: 900, height: 600)
        let fullView = ArcadeScreen()
            .frame(width: fullSize.width, height: fullSize.height)
        if let fullBitmap = renderBitmap(fullView, scale: 1) {
            let fullWidth = fullBitmap.pixelsWide
            let fullHeight = fullBitmap.pixelsHigh
            var marqueeGold = 0
            var panelRed = 0
            var sunWarm = 0
            for y in stride(from: 0, to: fullHeight, by: 2) {
                for x in stride(from: 0, to: fullWidth, by: 2) {
                    guard let pixel = color(fullBitmap, x: x, y: y) else { continue }
                    if y > Int(Double(fullHeight) * 0.11),
                       y < Int(Double(fullHeight) * 0.15),
                       pixel.red > 0.75, pixel.green > 0.55, pixel.blue < 0.55 {
                        marqueeGold += 1
                    }
                    if y > Int(Double(fullHeight) * 0.90),
                       pixel.red > 0.55,
                       pixel.red > pixel.green + 0.20,
                       pixel.red > pixel.blue + 0.20 {
                        panelRed += 1
                    }
                    if y > Int(Double(fullHeight) * 0.55),
                       y < Int(Double(fullHeight) * 0.70),
                       x > Int(Double(fullWidth) * 0.40),
                       x < Int(Double(fullWidth) * 0.60),
                       pixel.red > 0.55,
                       pixel.green > 0.30,
                       pixel.red > pixel.blue + 0.15 {
                        sunWarm += 1
                    }
                }
            }
            expect(
                "arcade screen: the marquee has gold lighting",
                marqueeGold > 10,
                "\(marqueeGold) gold samples"
            )
            expect(
                "arcade screen: the control panel has a red button",
                panelRed > 5,
                "\(panelRed) red samples"
            )
            expect(
                "arcade screen: the sun glows above the grid",
                sunWarm > 30,
                "\(sunWarm) warm samples"
            )
        } else {
            fail("arcade screen: the full cabinet render is empty")
        }

        // The cabinet is a style, not a theme: the same frame on the black and
        // white lyric themes must paint the same screen behind the same ink.
        let blackLook = LyricsLook(
            style: .arcade, theme: .black, backdrop: .noir, track: nil
        )
        let blackView = LyricsCanvas(
            lines: DemoLyrics.lines,
            style: .arcade,
            theme: .black,
            colors: blackLook.colors,
            position: { _ in 4.2 },
            paused: true
        )
        .frame(width: size.width, height: size.height)
        .background(ArcadeScreen())
        if let blackBitmap = renderBitmap(blackView, scale: 2),
           let whiteCorner = color(bitmap, x: 6, y: 6),
           let blackCorner = color(blackBitmap, x: 6, y: 6) {
            expect(
                "arcade screen: the cabinet does not change with the lyric theme",
                close(blackCorner, whiteCorner),
                "\(blackCorner) vs \(whiteCorner)"
            )
        } else {
            fail("arcade screen: the black-theme render is empty")
        }

        // The island card carries the same cabinet, its header sits on the
        // screen, and its pixel name uses the face.
        let cardLook = LyricsLook(
            style: .arcade, theme: .white, backdrop: .noir, track: nil
        )
        let track = Track(
            source: .sample,
            title: "Midnight Drive",
            artist: "Notch Player",
            album: "Demo",
            duration: 214,
            position: 12,
            isPlaying: true,
            artwork: nil,
            filePath: nil
        )
        let cardSize = CGSize(width: 404, height: 184)
        let card = IslandLyricsPage(
            track: track,
            lines: DemoLyrics.lines,
            status: "",
            style: .arcade,
            theme: .white,
            colors: cardLook.colors,
            source: .local,
            position: { _ in 4.2 }
        )
        .frame(width: cardSize.width, height: cardSize.height)
        if let cardBitmap = renderBitmap(card, scale: 2) {
            let cardWidth = cardBitmap.pixelsWide
            let cardHeight = cardBitmap.pixelsHigh
            if let corner = color(cardBitmap, x: 6, y: 6) {
                expect(
                    "arcade screen: the island card is a dark cabinet",
                    luminance(corner) < 0.15,
                    "\(corner)"
                )
            }
            var cardWhite = 0
            var cardHeaderGold = 0
            for y in stride(from: Int(Double(cardHeight) * 0.20), to: cardHeight - 2, by: 2) {
                for x in stride(from: 2, to: cardWidth - 2, by: 2) {
                    guard let pixel = color(cardBitmap, x: x, y: y) else { continue }
                    if pixel.red > 0.86 && pixel.green > 0.86 && pixel.blue > 0.86 {
                        cardWhite += 1
                    }
                }
            }
            for y in stride(from: 2, to: Int(Double(cardHeight) * 0.16), by: 1) {
                for x in stride(from: 2, to: Int(Double(cardWidth) * 0.35), by: 1) {
                    guard let pixel = color(cardBitmap, x: x, y: y) else { continue }
                    if pixel.red > 0.78 && pixel.green > 0.60 && pixel.blue < 0.55 {
                        cardHeaderGold += 1
                    }
                }
            }
            expect(
                "arcade screen: the island card draws its pixel line",
                cardWhite > 20,
                "\(cardWhite) white samples"
            )
            expect(
                "arcade screen: the card's style name is a gold pixel label",
                cardHeaderGold > 4,
                "\(cardHeaderGold) gold header samples"
            )
        } else {
            fail("arcade screen: the island card did not render")
        }

        // The real display's menu bar and Dock: the stage keeps the cabinet
        // and words inside the visible frame. The green bands stand in for
        // the system chrome, so a clipped marquee, score, panel or lyric
        // shows up as a green sample where the cabinet should be.
        guard let screen = ScreenChoice.preferred() ?? NSScreen.main else {
            fail("arcade screen: no screen for the real-size stage")
            return
        }
        let screenFrame = screen.frame
        let visibleFrame = screen.visibleFrame
        let topInset = max(0, screenFrame.maxY - visibleFrame.maxY)
        let leftInset = max(0, visibleFrame.minX - screenFrame.minX)
        let bottomInset = max(0, visibleFrame.minY - screenFrame.minY)
        let rightInset = max(0, screenFrame.maxX - visibleFrame.maxX)
        let stageSize = screenFrame.size
        let contentSize = CGSize(
            width: stageSize.width - leftInset - rightInset,
            height: stageSize.height - topInset - bottomInset
        )

        // Render the real stage view, not a copy of its layers: this proves the
        // stage itself applies the menu-bar and Dock padding.
        let stageSettings = AppSettings.shared
        let previousStyle = stageSettings.lyricsStyle
        let previousTheme = stageSettings.lyricsTheme
        let previousBackdrop = stageSettings.flowersBackdrop
        let previousStageVisible = stageSettings.stageVisible
        stageSettings.lyricsStyle = .arcade
        stageSettings.lyricsTheme = .black
        stageSettings.flowersBackdrop = .noir
        stageSettings.stageVisible = false
        let stagePlayer = NowPlayingService()
        stagePlayer.seedSample()
        // Pin the sample inside a line so the still render never lands on a
        // gap or the prelude, where the words would be unlit.
        stagePlayer.alignDemo(to: DemoLyrics.previewTime)
        let stageInsets = StageInsets()
        stageInsets.edgeInsets = EdgeInsets(
            top: topInset,
            leading: leftInset,
            bottom: bottomInset,
            trailing: rightInset
        )
        let stageView = LyricsStageView(
            player: stagePlayer,
            lyrics: LyricsService(),
            settings: stageSettings,
            insets: stageInsets
        )
        .frame(width: stageSize.width, height: stageSize.height)
        .background(Color.green)
        defer {
            stageSettings.lyricsStyle = previousStyle
            stageSettings.lyricsTheme = previousTheme
            stageSettings.flowersBackdrop = previousBackdrop
            stageSettings.stageVisible = previousStageVisible
        }
        if let stageBitmap = renderBitmap(stageView, scale: 1) {
            let width = stageBitmap.pixelsWide
            let height = stageBitmap.pixelsHigh
            if topInset > 0 {
                let top = color(stageBitmap, x: width / 2, y: Int(topInset / 2))
                let cabinetTop = color(
                    stageBitmap, x: width / 2, y: Int(topInset) + 2
                )
                expect(
                    "arcade screen: the stage clears the menu bar",
                    top.map { $0.green > 0.6 && $0.red < 0.3 && $0.blue < 0.4 } == true
                        && cabinetTop.map { luminance($0) < 0.2 } == true,
                    "top \(String(describing: top)), cabinet \(String(describing: cabinetTop))"
                )
            }
            if bottomInset > 0 {
                let bottom = color(
                    stageBitmap, x: width / 2, y: height - Int(bottomInset / 2)
                )
                let cabinetBottom = color(
                    stageBitmap,
                    x: width / 2,
                    y: height - Int(bottomInset) - 2
                )
                expect(
                    "arcade screen: the stage clears the Dock",
                    bottom.map { $0.green > 0.6 && $0.red < 0.3 && $0.blue < 0.4 } == true
                        && cabinetBottom.map { luminance($0) < 0.2 } == true,
                    "bottom \(String(describing: bottom)), cabinet \(String(describing: cabinetBottom))"
                )
            }
            if leftInset > 0 {
                let left = color(stageBitmap, x: Int(leftInset / 2), y: height / 2)
                let cabinetLeft = color(
                    stageBitmap, x: Int(leftInset) + 2, y: height / 2
                )
                expect(
                    "arcade screen: the stage clears the left screen edge",
                    left.map { $0.green > 0.6 && $0.red < 0.3 && $0.blue < 0.4 } == true
                        && cabinetLeft.map { luminance($0) < 0.2 } == true,
                    "left \(String(describing: left)), cabinet \(String(describing: cabinetLeft))"
                )
            }
            if rightInset > 0 {
                let right = color(
                    stageBitmap, x: width - Int(rightInset / 2), y: height / 2
                )
                let cabinetRight = color(
                    stageBitmap, x: width - Int(rightInset) - 2, y: height / 2
                )
                expect(
                    "arcade screen: the stage clears the right screen edge",
                    right.map { $0.green > 0.6 && $0.red < 0.3 && $0.blue < 0.4 } == true
                        && cabinetRight.map { luminance($0) < 0.2 } == true,
                    "right \(String(describing: right)), cabinet \(String(describing: cabinetRight))"
                )
            }

            let layout = ArcadeCabinetLayout(size: contentSize)
            let marquee = layout.marqueeRect.offsetBy(dx: leftInset, dy: topInset)
            let panel = layout.panelRect.offsetBy(dx: leftInset, dy: topInset)
            let screenRect = layout.screen.offsetBy(dx: leftInset, dy: topInset)
            var marqueeGold = 0
            var scoreCyan = 0
            var scoreMagenta = 0
            var panelRed = 0
            var panelGold = 0
            var lyricWhite = 0
            for y in stride(from: Int(marquee.minY), to: Int(marquee.maxY), by: 2) {
                for x in stride(from: Int(marquee.minX), to: Int(marquee.maxX), by: 2) {
                    guard let pixel = color(stageBitmap, x: x, y: y) else { continue }
                    if pixel.red > 0.75, pixel.green > 0.55, pixel.blue < 0.55 {
                        marqueeGold += 1
                    }
                }
            }
            let scoreTop = Int(screenRect.minY + screenRect.height * 0.02)
            let scoreBottom = Int(screenRect.minY + screenRect.height * 0.10)
            for y in stride(from: scoreTop, to: scoreBottom, by: 1) {
                for x in stride(from: Int(screenRect.minX), to: Int(screenRect.maxX), by: 2) {
                    guard let pixel = color(stageBitmap, x: x, y: y) else { continue }
                    if pixel.blue > 0.70, pixel.green > 0.60, pixel.red < 0.45 {
                        scoreCyan += 1
                    }
                    if pixel.red > 0.70, pixel.blue > 0.45, pixel.green < 0.45 {
                        scoreMagenta += 1
                    }
                }
            }
            for y in stride(from: Int(panel.minY), to: Int(panel.maxY), by: 1) {
                for x in stride(from: Int(panel.minX), to: Int(panel.maxX), by: 2) {
                    guard let pixel = color(stageBitmap, x: x, y: y) else { continue }
                    if pixel.red > 0.55,
                       pixel.red > pixel.green + 0.20,
                       pixel.red > pixel.blue + 0.20 {
                        panelRed += 1
                    }
                    if pixel.red > 0.75, pixel.green > 0.55, pixel.blue < 0.55 {
                        panelGold += 1
                    }
                }
            }
            let lyricTop = Int(screenRect.minY + screenRect.height * 0.20)
            let lyricBottom = Int(screenRect.minY + screenRect.height * 0.80)
            for y in stride(from: lyricTop, to: lyricBottom, by: 2) {
                for x in stride(
                    from: Int(screenRect.minX + screenRect.width * 0.15),
                    to: Int(screenRect.maxX - screenRect.width * 0.15),
                    by: 2
                ) {
                    guard let pixel = color(stageBitmap, x: x, y: y) else { continue }
                    if pixel.red > 0.86, pixel.green > 0.86, pixel.blue > 0.86 {
                        lyricWhite += 1
                    }
                }
            }
            expect(
                "arcade screen: the real-size marquee has gold lighting",
                marqueeGold > 10,
                "\(marqueeGold) gold samples"
            )
            expect(
                "arcade screen: the real-size score labels are lit",
                scoreCyan > 5 && scoreMagenta > 5,
                "cyan \(scoreCyan), magenta \(scoreMagenta)"
            )
            expect(
                "arcade screen: the real-size control panel is lit",
                panelRed > 5 && panelGold > 5,
                "red \(panelRed), gold \(panelGold)"
            )
            expect(
                "arcade screen: the real-size lyrics are inside the visible frame",
                lyricWhite > 100,
                "\(lyricWhite) white samples"
            )
        } else {
            fail("arcade screen: the real-size stage did not render")
        }
    }

    // MARK: - Helpers

    private typealias RGB = (red: Double, green: Double, blue: Double)

    private static func color(_ bitmap: NSBitmapImageRep, x: Int, y: Int) -> RGB? {
        guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else {
            return nil
        }
        return (
            Double(color.redComponent),
            Double(color.greenComponent),
            Double(color.blueComponent)
        )
    }

    private static func rgb(_ color: Color) -> RGB {
        guard let srgb = NSColor(color).usingColorSpace(.sRGB) else { return (0, 0, 0) }
        return (
            Double(srgb.redComponent),
            Double(srgb.greenComponent),
            Double(srgb.blueComponent)
        )
    }

    private static func close(_ a: RGB, _ b: RGB, tolerance: Double = 0.02) -> Bool {
        abs(a.red - b.red) < tolerance
            && abs(a.green - b.green) < tolerance
            && abs(a.blue - b.blue) < tolerance
    }

    private static func luminance(_ color: RGB) -> Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.red)
            + 0.7152 * linear(color.green)
            + 0.0722 * linear(color.blue)
    }

}
#endif
