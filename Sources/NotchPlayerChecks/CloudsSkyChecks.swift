#if DEBUG
import AppKit
import Foundation
import SwiftUI
@testable import NotchPlayerCore

/// The Clouds sky: the palette itself, the way the look resolves it, and what
/// the renderer actually puts on the canvas. The picker's press is checked in
/// the Dashboard UI check; these are the colours and pixels behind that choice.
extension SelfTest {
    @MainActor
    static func checkCloudsSky() {
        let sky = CloudsSky.day
        let zenith = rgb(sky.zenith)
        let horizon = rgb(sky.horizon)
        let rim = rgb(sky.rim)

        expect(
            "clouds sky: the zenith is blue, not grey",
            zenith.blue > zenith.green && zenith.green > zenith.red,
            "\(zenith)"
        )
        expect(
            "clouds sky: the horizon is paler than the zenith",
            luminance(horizon) > luminance(zenith) + 0.12,
            "\(luminance(zenith)) to \(luminance(horizon))"
        )
        expect(
            "clouds sky: the rim is a deep navy",
            rim.blue > rim.red && luminance(rim) < 0.1,
            "\(rim)"
        )
        // The render checks tell the stroke from the wallpaper by this window,
        // so the gradient has to stay outside it.
        expect(
            "clouds sky: the gradient cannot pass for the rim",
            !isRim(zenith) && !isRim(horizon),
            "zenith \(zenith), horizon \(horizon)"
        )
        expect(
            "clouds sky: the default word colour is the sun",
            close(rgb(sky.accent), (1.0, 0.80, 0.32)),
            "\(rgb(sky.accent))"
        )

        // The look is the one place the island, stage and preview agree.
        let onSky = LyricsLook(
            style: .clouds, theme: .black, backdrop: .noir, track: nil,
            cloudsBackdrop: .sky
        )
        let themed = LyricsLook(
            style: .clouds, theme: .black, backdrop: .noir, track: nil,
            cloudsBackdrop: .theme
        )
        let otherStyle = LyricsLook(
            style: .lines, theme: .black, backdrop: .noir, track: nil,
            cloudsBackdrop: .sky
        )
        expect("clouds sky: the Clouds look carries the sky", onSky.clouds != nil)
        expect("clouds sky: the black stage has no sky", themed.clouds == nil)
        expect(
            "clouds sky: the sky belongs to Clouds alone",
            otherStyle.clouds == nil
        )
        expect(
            "clouds sky: the sky turns Default into the sun",
            close(rgb(onSky.colors.accent), rgb(sky.accent))
                && !close(rgb(themed.colors.accent), rgb(sky.accent)),
            "sky \(rgb(onSky.colors.accent)), stage \(rgb(themed.colors.accent))"
        )
        expect(
            "clouds sky: the card's ink is dark on the sky",
            luminance(rgb(onSky.ink)) < 0.06,
            "\(rgb(onSky.ink))"
        )

        // What the canvas paints: a blue gradient behind white cloud bodies
        // with the navy rim, and no black stage left showing.
        let size = CGSize(width: 640, height: 190)
        let skyView = LyricsCanvas(
            lines: DemoLyrics.lines,
            style: .clouds,
            theme: .black,
            colors: onSky.colors,
            clouds: onSky.clouds,
            position: { _ in 4.2 },
            paused: true
        )
        .frame(width: size.width, height: size.height)
        .background(onSky.backdrop)

        // The stroke is about a pixel and a half at this size; render at 2× so
        // the rim is resolved as pixels to sample rather than a blend that
        // never quite reaches its own colour.
        guard let bitmap = renderBitmap(skyView, scale: 2) else {
            fail("clouds sky: the sky render is empty")
            return
        }
        guard let top = bitmap.colorAt(x: 6, y: 4)?.usingColorSpace(.sRGB),
              let bottom = bitmap.colorAt(x: 6, y: bitmap.pixelsHigh - 5)?.usingColorSpace(.sRGB) else {
            fail("clouds sky: the sky render has no corners")
            return
        }
        let topRGB = components(top)
        let bottomRGB = components(bottom)
        // The order matters as much as the hue: the sky is deeper overhead
        // and paler at the horizon, so a flipped gradient fails here.
        expect(
            "clouds sky: the canvas falls from a deep blue top to a pale horizon",
            topRGB.blue > topRGB.red && bottomRGB.blue > bottomRGB.red
                && luminance(bottomRGB) > luminance(topRGB) + 0.10,
            "top \(topRGB), bottom \(bottomRGB)"
        )

        let skyCounts = cloudPixelCounts(bitmap)
        expect(
            "clouds sky: the cloud bodies stay white",
            skyCounts.white > 40,
            "\(skyCounts.white) white samples"
        )
        // Clouds has a diffuse shadow, not a hard rim. Compare it with the
        // sky at the same row: the haze is darker than that background, while
        // the white body and the gold word are lighter than it.
        let shadowSamples = softShadowCount(bitmap)
        expect(
            "clouds sky: the soft navy shadow is drawn around them",
            shadowSamples > 10,
            "\(shadowSamples) darker samples"
        )

        // The black stage is untouched by all of this.
        let blackView = LyricsCanvas(
            lines: DemoLyrics.lines,
            style: .clouds,
            theme: .black,
            colors: themed.colors,
            clouds: themed.clouds,
            position: { _ in 4.2 },
            paused: true
        )
        .frame(width: size.width, height: size.height)
        .background(themed.backdrop)
        if let blackBitmap = renderBitmap(blackView) {
            if let corner = blackBitmap.colorAt(x: 4, y: 4)?.usingColorSpace(.sRGB) {
                expect(
                    "clouds sky: the black stage still starts black",
                    luminance(components(corner)) < 0.02,
                    "\(components(corner))"
                )
            } else {
                fail("clouds sky: the black stage has no corner")
            }
        } else {
            fail("clouds sky: the black stage render is empty")
        }

        // The island's second page paints the sky as its own paper, so the
        // card and the Dashboard preview cannot disagree about the backdrop.
        // The card carries the sample track, so the header is drawn in full:
        // the style name, the LOCAL badge, the DEMO badge and the title.
        let sampleTrack = Track(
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
            track: sampleTrack,
            lines: DemoLyrics.lines,
            status: "",
            style: .clouds,
            theme: .black,
            colors: onSky.colors,
            clouds: onSky.clouds,
            source: .local,
            position: { _ in 4.2 }
        )
        .frame(width: cardSize.width, height: cardSize.height)
        // 2× resolves the card's hairline stroke and keeps the corner samples
        // clear of the header text.
        if let cardBitmap = renderBitmap(card, scale: 2) {
            let corners = [
                CGPoint(x: 60, y: 60),
                CGPoint(x: cardBitmap.pixelsWide - 61, y: 60),
                CGPoint(x: 60, y: cardBitmap.pixelsHigh - 61),
                CGPoint(x: cardBitmap.pixelsWide - 61, y: cardBitmap.pixelsHigh - 61)
            ].compactMap {
                cardBitmap.colorAt(x: Int($0.x), y: Int($0.y))?.usingColorSpace(.sRGB)
            }
            expect(
                "clouds sky: the island card is papered in the sky",
                corners.count == 4 && corners.allSatisfy { corner in
                    let pixel = components(corner)
                    return pixel.blue > pixel.red + 0.12 && luminance(pixel) > 0.12
                },
                "\(corners.map(components))"
            )
            // Paper alone would pass the corner test even if the canvas never
            // drew, so the card has to show its own cloud letters too. The
            // band starts below the header, whose white chrome would otherwise
            // count as a letter.
            let belowHeader = CGRect(
                x: 0,
                y: CGFloat(cardBitmap.pixelsHigh) * 0.25,
                width: CGFloat(cardBitmap.pixelsWide),
                height: CGFloat(cardBitmap.pixelsHigh) * 0.75
            )
            let cardCounts = cloudPixelCounts(cardBitmap, in: belowHeader)
            expect(
                "clouds sky: the island card draws its cloud letters",
                cardCounts.white > 20,
                "\(cardCounts.white) white samples"
            )
            // The header is chrome rather than cloud letters: the style
            // name and badges on the left, the track title on the right.
            // The title has its own expression, so it is sampled in its own
            // half: a header that only drew the style name fails here.
            let headerLeft = cloudPixelCounts(
                cardBitmap,
                in: CGRect(
                    x: 30,
                    y: 8,
                    width: CGFloat(cardBitmap.pixelsWide) * 0.45,
                    height: 44
                )
            ).chrome
            let headerRight = cloudPixelCounts(
                cardBitmap,
                in: CGRect(
                    x: CGFloat(cardBitmap.pixelsWide) * 0.55,
                    y: 8,
                    width: CGFloat(cardBitmap.pixelsWide) * 0.45 - 24,
                    height: 44
                )
            ).chrome
            expect(
                "clouds sky: the island header keeps its white chrome",
                headerLeft > 10,
                "\(headerLeft) white samples in the header band"
            )
            expect(
                "clouds sky: the island header draws the track title in white",
                headerRight > 4,
                "\(headerRight) white samples beside the title"
            )
        } else {
            fail("clouds sky: the island card did not render")
        }

        // The empty island carries no cloud letters, so its status has to read
        // on the blue by itself. The Automation hint is the longest status the
        // card ever shows and wraps to three lines, so it also catches a chip
        // that clipped at the card's edge or ran under the header.
        let hint = "Allow Notch Player to control Music and Spotify in System Settings → Privacy & Security → Automation."
        let hintCard = IslandLyricsPage(
            track: nil,
            lines: [],
            status: hint,
            style: .clouds,
            theme: .black,
            colors: onSky.colors,
            clouds: onSky.clouds,
            source: .local,
            position: { _ in 0 }
        )
        .frame(width: cardSize.width, height: cardSize.height)
        if let hintBitmap = renderBitmap(hintCard, scale: 2) {
            let width = CGFloat(hintBitmap.pixelsWide)
            let height = CGFloat(hintBitmap.pixelsHigh)
            let middle = cloudPixelCounts(
                hintBitmap,
                in: CGRect(x: 0, y: height * 0.2, width: width, height: height * 0.75)
            )
            expect(
                "clouds sky: a long status still sits on its white chip",
                middle.white > 200 && middle.rim > 20,
                "\(middle.white) white, \(middle.rim) navy samples"
            )
            // The strips stop short of the rounded corners, whose own
            // antialiasing against the transparent page goes white.
            let edges = [
                CGRect(x: 0, y: height * 0.2, width: 12, height: height * 0.6),
                CGRect(x: width - 12, y: height * 0.2, width: 12, height: height * 0.6),
                CGRect(x: width * 0.15, y: height - 12, width: width * 0.7, height: 12)
            ]
            let offCard = edges.map { cloudPixelCounts(hintBitmap, in: $0).white }
                .reduce(0, +)
            expect(
                "clouds sky: the long status chip stays inside the card",
                offCard == 0,
                "\(offCard) white samples on the card's edge"
            )
        } else {
            fail("clouds sky: the long status card did not render")
        }

        let placeholderView = LyricsCanvas(
            lines: [],
            style: .clouds,
            theme: .black,
            colors: onSky.colors,
            clouds: onSky.clouds,
            position: { _ in 0 },
            paused: true,
            placeholder: "Looking for lyrics…"
        )
        .frame(width: size.width, height: size.height)
        .background(onSky.backdrop)
        if let placeholderBitmap = renderBitmap(placeholderView, scale: 2) {
            let counts = cloudPixelCounts(placeholderBitmap)
            expect(
                "clouds sky: the stage placeholder is white on the sky",
                counts.white > 40,
                "\(counts.white) white samples"
            )
            expect(
                "clouds sky: the stage placeholder wears the navy halo",
                counts.rim > 5,
                "\(counts.rim) navy samples"
            )
        } else {
            fail("clouds sky: the placeholder render is empty")
        }

        // A script Sniglet cannot draw falls back to the system face. On the
        // sky that is a white body with a soft navy halo; on the white stage it
        // is the theme's dark ink, or the line would be white on white. These
        // are the two surfaces where the fallback could vanish, so both are
        // rendered rather than trusted.
        let hebrew = [
            LyricLine(start: 0, text: "שלום עולם"),
            LyricLine(start: 3, text: "אני שומע את השיר"),
            LyricLine(start: 6, text: "הלילה נפתח לרווחה")
        ]
        let rtlSkyView = LyricsCanvas(
            lines: hebrew,
            style: .clouds,
            theme: .black,
            colors: onSky.colors,
            clouds: onSky.clouds,
            position: { _ in 4.2 },
            paused: true
        )
        .frame(width: size.width, height: size.height)
        .background(onSky.backdrop)
        if let rtlSkyBitmap = renderBitmap(rtlSkyView) {
            let counts = cloudPixelCounts(rtlSkyBitmap)
            expect(
                "clouds sky: an RTL line keeps a white body on the sky",
                counts.white > 6,
                "\(counts.white) white samples"
            )
            // The fallback's halo is a soft haze, so it is not required to
            // reach the hard-rim threshold. Its white body on blue is what has
            // to remain legible, and the visual matrix holds its shape.
        } else {
            fail("clouds sky: the RTL render on the sky is empty")
        }

        let onWhite = LyricsLook(
            style: .clouds, theme: .white, backdrop: .noir, track: nil,
            cloudsBackdrop: .theme
        )
        let rtlWhiteView = LyricsCanvas(
            lines: hebrew,
            style: .clouds,
            theme: .white,
            colors: onWhite.colors,
            clouds: onWhite.clouds,
            position: { _ in 4.2 },
            paused: true
        )
        .frame(width: size.width, height: size.height)
        .background(onWhite.backdrop)
        if let whiteBitmap = renderBitmap(rtlWhiteView) {
            let counts = cloudPixelCounts(whiteBitmap)
            expect(
                "clouds sky: an RTL line is dark ink on the white stage",
                counts.ink > 6,
                "\(counts.ink) ink samples"
            )
            if let corner = whiteBitmap.colorAt(x: 4, y: 4)?.usingColorSpace(.sRGB) {
                expect(
                    "clouds sky: the white stage is still paper white",
                    luminance(components(corner)) > 0.9,
                    "\(components(corner))"
                )
            } else {
                fail("clouds sky: the white stage has no corner")
            }
        } else {
            fail("clouds sky: the RTL render on white is empty")
        }

        // The picker's mapping between one row's stages and the two stored
        // settings, so the sky never leaks onto another style's theme.
        let settings = AppSettings.shared
        let style = settings.lyricsStyle
        let theme = settings.lyricsTheme
        let backdrop = settings.cloudsBackdrop
        defer {
            settings.lyricsStyle = style
            settings.lyricsTheme = theme
            settings.cloudsBackdrop = backdrop
        }
        settings.lyricsStyle = .clouds
        settings.lyricsTheme = .black
        settings.cloudsBackdrop = .theme
        settings.cloudsStage = .sky
        expect(
            "clouds stage: Sky stores the sky and leaves the theme alone",
            settings.cloudsBackdrop == .sky && settings.lyricsTheme == .black,
            "backdrop \(settings.cloudsBackdrop.rawValue), theme \(settings.lyricsTheme.rawValue)"
        )
        expect("clouds stage: the row reads Sky back", settings.cloudsStage == .sky)
        expect(
            "clouds stage: the sky is written to the defaults",
            UserDefaults.standard.string(forKey: "np.cloudsBackdrop")
                == CloudsBackdrop.sky.rawValue
        )
        settings.cloudsStage = .white
        expect(
            "clouds stage: White writes the shared lyric theme and drops the sky",
            settings.cloudsBackdrop == .theme && settings.lyricsTheme == .white
        )
        settings.cloudsStage = .black
        expect(
            "clouds stage: Black writes the shared lyric theme",
            settings.cloudsBackdrop == .theme && settings.lyricsTheme == .black
        )
        expect("clouds stage: the row reads Black back", settings.cloudsStage == .black)
        expect(
            "clouds stage: Arcade no longer uses the Clouds sky",
            !LyricsStyle.arcade.usesSky
        )
    }

    // MARK: - Colour helpers

    private typealias RGB = (red: Double, green: Double, blue: Double)

    /// What a Clouds render contains in a region (the whole bitmap by
    /// default): white bodies, navy pixels, the dark ink of the white stage and
    /// the pale chrome of the card's header.
    private static func cloudPixelCounts(
        _ bitmap: NSBitmapImageRep,
        in region: CGRect? = nil
    ) -> (white: Int, rim: Int, ink: Int, chrome: Int) {
        let bounds = region ?? CGRect(
            x: 0,
            y: 0,
            width: bitmap.pixelsWide,
            height: bitmap.pixelsHigh
        )
        let x0 = max(0, Int(bounds.minX))
        let x1 = min(bitmap.pixelsWide, Int(bounds.maxX))
        let y0 = max(0, Int(bounds.minY))
        let y1 = min(bitmap.pixelsHigh, Int(bounds.maxY))
        var white = 0
        var rim = 0
        var ink = 0
        var chrome = 0
        for y in stride(from: y0, to: y1, by: 2) {
            for x in stride(from: x0, to: x1, by: 2) {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let pixel = components(color)
                if pixel.red > 0.86 && pixel.green > 0.86 && pixel.blue > 0.86 { white += 1 }
                if isRim(pixel) { rim += 1 }
                if pixel.red < 0.15 && pixel.green < 0.15 && pixel.blue < 0.15 { ink += 1 }
                // Chrome is paler than any point of the sky gradient, whose
                // red never reaches 0.45, so blue paper cannot pass for it.
                if pixel.red > 0.62 && pixel.green > 0.70 && pixel.blue > 0.78 { chrome += 1 }
            }
        }
        return (white, rim, ink, chrome)
    }

    /// A pixel that can only be the navy rim: the sky's own gradient is far
    /// lighter in green, so wallpaper can never pass for a stroke.
    private static func isRim(_ pixel: RGB) -> Bool {
        luminance(pixel) < 0.09 && pixel.green < 0.30 && pixel.blue > pixel.red + 0.1
    }

    /// How many interior pixels are darker than the sky at the same row. The
    /// sky is a vertical gradient, so the clean left edge is the exact
    /// background for that row. White bodies and the gold word are lighter and
    /// are ignored; the remaining darker blue is the diffuse Clouds shadow.
    private static func softShadowCount(_ bitmap: NSBitmapImageRep) -> Int {
        let width = bitmap.pixelsWide
        let height = bitmap.pixelsHigh
        guard width > 48, height > 8 else { return 0 }
        var count = 0
        for y in stride(from: 4, to: height - 4, by: 2) {
            guard let edge = bitmap.colorAt(x: 4, y: y)?.usingColorSpace(.sRGB) else { continue }
            let background = luminance(components(edge))
            for x in stride(from: 20, to: width - 20, by: 2) {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let pixel = components(color)
                guard pixel.red < 0.5, pixel.blue > pixel.red + 0.1 else { continue }
                if background - luminance(pixel) > 0.035 { count += 1 }
            }
        }
        return count
    }

    private static func components(_ color: NSColor) -> RGB {
        (
            Double(color.redComponent),
            Double(color.greenComponent),
            Double(color.blueComponent)
        )
    }

    private static func rgb(_ color: Color) -> RGB {
        guard let srgb = NSColor(color).usingColorSpace(.sRGB) else { return (0, 0, 0) }
        return components(srgb)
    }

    private static func close(_ a: RGB, _ b: RGB, tolerance: Double = 0.01) -> Bool {
        abs(a.red - b.red) < tolerance
            && abs(a.green - b.green) < tolerance
            && abs(a.blue - b.blue) < tolerance
    }

    /// WCAG relative luminance, for "paler", "darker" and "still black".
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
