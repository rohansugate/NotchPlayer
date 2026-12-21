import AppKit
import SwiftUI

/// One of Type Garden's garden palettes: the paper the line is drawn on, the
/// roses, the vines and the words. The swatch row shows the paper and the rose;
/// the rest follows them.
struct FlowersPalette {
    let background: Color
    let rose: Color
    let stem: Color
    let line: Color
    let ink: Color
    fileprivate let backgroundRGB: FlowersRGB
    fileprivate let roseRGB: FlowersRGB

    fileprivate init(
        background: FlowersRGB,
        rose: FlowersRGB,
        stem: FlowersRGB,
        line: FlowersRGB,
        ink: FlowersRGB
    ) {
        self.backgroundRGB = background
        self.roseRGB = rose
        self.background = background.color
        self.rose = rose.color
        self.stem = stem.color
        self.line = line.color
        self.ink = ink.color
    }
}

/// The background choices for the Flowers style: Type Garden's ten papers, and
/// a cover match that picks the paper nearest the album's own colours. The
/// choice is stored, not the resolved palette, so a new cover repaints the
/// match on its own.
enum FlowersBackdrop: String, CaseIterable, Identifiable {
    case noir, paper, midnight, olive, orchid, forest, scarlet, wheat, blush, graphite, album

    var id: String { rawValue }

    /// The ten fixed papers, in the order of Type Garden's swatch row. The
    /// cover match is offered after them, not as an eleventh paper.
    static let gardens: [FlowersBackdrop] = allCases.filter { $0 != .album }

    var title: String {
        switch self {
        case .noir: return "Rose Noir"
        case .paper: return "Paper"
        case .midnight: return "Midnight"
        case .olive: return "Olive"
        case .orchid: return "Orchid"
        case .forest: return "Forest"
        case .scarlet: return "Scarlet"
        case .wheat: return "Wheat"
        case .blush: return "Blush"
        case .graphite: return "Graphite"
        case .album: return "Match Album Cover"
        }
    }

    /// The line under the swatches: the chosen paper's name, and for the cover
    /// match the paper it actually resolved to. With no sleeve there is nothing
    /// to match, so it names the fallback instead of claiming a match.
    func caption(cover: [Color]) -> String {
        guard self == .album else { return title }
        guard !cover.isEmpty else { return "Match the album cover · Rose Noir until a cover plays" }
        return "Matched to the album cover · \(FlowersPalette.matchedChoice(for: cover).title)"
    }

    fileprivate var palette: FlowersPalette? {
        switch self {
        case .noir: return .noir
        case .paper: return .paper
        case .midnight: return .midnight
        case .olive: return .olive
        case .orchid: return .orchid
        case .forest: return .forest
        case .scarlet: return .scarlet
        case .wheat: return .wheat
        case .blush: return .blush
        case .graphite: return .graphite
        case .album: return nil
        }
    }
}

extension FlowersPalette {
    /// The paper for a stored choice. The match resolves against the cover's
    /// own colours, so this is called wherever a Flowers surface paints.
    static func resolved(_ choice: FlowersBackdrop, cover: [Color]) -> FlowersPalette {
        guard choice != .album else { return match(cover) }
        return choice.palette ?? noir
    }

    /// The palette that sits closest to the album's colours: the paper and the
    /// rose each have to find a neighbour on the cover, so a navy sleeve with a
    /// coral print takes Midnight, not just any dark paper.
    static func matchedChoice(for cover: [Color]) -> FlowersBackdrop {
        let samples = cover.compactMap(FlowersRGB.init(color:))
        guard !samples.isEmpty else { return .noir }
        let ranked = FlowersBackdrop.gardens.compactMap { choice -> (FlowersBackdrop, Double)? in
            guard let palette = choice.palette else { return nil }
            return (choice, palette.distance(to: samples))
        }
        return ranked.min { $0.1 < $1.1 }?.0 ?? .noir
    }

    private static func match(_ cover: [Color]) -> FlowersPalette {
        matchedChoice(for: cover).palette ?? noir
    }

    /// A surface with no stored Flowers choice falls back to the old
    /// theme-matched pair, so a direct render still honours black or white.
    static func themeDefault(_ theme: LyricsTheme) -> FlowersPalette {
        theme == .white ? white : noir
    }

    /// The paper carries most of the match because it is the surface the user
    /// is choosing; the rose is the accent. Without that weight a nearly black
    /// paper with a dark rose could beat Rose Noir on a black sleeve.
    fileprivate func distance(to cover: [FlowersRGB]) -> Double {
        let paper = cover.map { $0.distance(to: backgroundRGB) }.min() ?? 1
        let bloom = cover.map { $0.distance(to: roseRGB) }.min() ?? 1
        return paper * 0.75 + bloom * 0.25
    }
}

/// The colours, in sRGB, so the cover match can measure them as numbers rather
/// than relying on a view to resolve a `Color`.
fileprivate struct FlowersRGB {
    let red: Double
    let green: Double
    let blue: Double

    var color: Color { Color(red: red, green: green, blue: blue) }

    init(_ red: Double, _ green: Double, _ blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init?(color: Color) {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        self.init(
            Double(rgb.redComponent),
            Double(rgb.greenComponent),
            Double(rgb.blueComponent)
        )
    }

    /// A weighted RGB distance: green carries the eye more than red or blue,
    /// which keeps the match from preferring a paper on one stray channel.
    func distance(to other: FlowersRGB) -> Double {
        let red = red - other.red
        let green = green - other.green
        let blue = blue - other.blue
        return (0.30 * red * red + 0.59 * green * green + 0.11 * blue * blue).squareRoot()
    }
}

extension FlowersPalette {
    /// Rose Noir, the palette the style was drawn in first.
    static let noir = FlowersPalette(
        background: FlowersRGB(0, 0, 0),
        rose: FlowersRGB(1, 20.0 / 255, 0),
        stem: FlowersRGB(50.0 / 255, 87.0 / 255, 1),
        line: FlowersRGB(1, 180.0 / 255, 168.0 / 255),
        ink: FlowersRGB(1, 1, 1)
    )

    /// Paper: a warm grey sheet with brick roses.
    static let paper = FlowersPalette(
        background: FlowersRGB(201.0 / 255, 196.0 / 255, 184.0 / 255),
        rose: FlowersRGB(178.0 / 255, 58.0 / 255, 34.0 / 255),
        stem: FlowersRGB(30.0 / 255, 44.0 / 255, 110.0 / 255),
        line: FlowersRGB(242.0 / 255, 199.0 / 255, 184.0 / 255),
        ink: FlowersRGB(26.0 / 255, 22.0 / 255, 17.0 / 255)
    )

    /// Midnight: navy paper and coral roses.
    static let midnight = FlowersPalette(
        background: FlowersRGB(16.0 / 255, 28.0 / 255, 66.0 / 255),
        rose: FlowersRGB(178.0 / 255, 75.0 / 255, 80.0 / 255),
        stem: FlowersRGB(109.0 / 255, 139.0 / 255, 1),
        line: FlowersRGB(1, 201.0 / 255, 188.0 / 255),
        ink: FlowersRGB(245.0 / 255, 239.0 / 255, 228.0 / 255)
    )

    /// Olive: a dark olive paper with amber roses.
    static let olive = FlowersPalette(
        background: FlowersRGB(14.0 / 255, 27.0 / 255, 18.0 / 255),
        rose: FlowersRGB(184.0 / 255, 110.0 / 255, 18.0 / 255),
        stem: FlowersRGB(154.0 / 255, 175.0 / 255, 98.0 / 255),
        line: FlowersRGB(244.0 / 255, 211.0 / 255, 164.0 / 255),
        ink: FlowersRGB(243.0 / 255, 237.0 / 255, 223.0 / 255)
    )

    /// Orchid: near-black purple and a magenta bloom.
    static let orchid = FlowersPalette(
        background: FlowersRGB(19.0 / 255, 8.0 / 255, 25.0 / 255),
        rose: FlowersRGB(162.0 / 255, 30.0 / 255, 187.0 / 255),
        stem: FlowersRGB(138.0 / 255, 107.0 / 255, 1),
        line: FlowersRGB(240.0 / 255, 197.0 / 255, 1),
        ink: FlowersRGB(245.0 / 255, 236.0 / 255, 247.0 / 255)
    )

    /// Forest: deep green with dusty pink roses.
    static let forest = FlowersPalette(
        background: FlowersRGB(11.0 / 255, 42.0 / 255, 29.0 / 255),
        rose: FlowersRGB(193.0 / 255, 141.0 / 255, 141.0 / 255),
        stem: FlowersRGB(121.0 / 255, 182.0 / 255, 156.0 / 255),
        line: FlowersRGB(247.0 / 255, 210.0 / 255, 212.0 / 255),
        ink: FlowersRGB(242.0 / 255, 238.0 / 255, 230.0 / 255)
    )

    /// Scarlet: a red paper with cream roses.
    static let scarlet = FlowersPalette(
        background: FlowersRGB(179.0 / 255, 33.0 / 255, 11.0 / 255),
        rose: FlowersRGB(207.0 / 255, 200.0 / 255, 186.0 / 255),
        stem: FlowersRGB(28.0 / 255, 42.0 / 255, 102.0 / 255),
        line: FlowersRGB(140.0 / 255, 35.0 / 255, 21.0 / 255),
        ink: FlowersRGB(1, 243.0 / 255, 230.0 / 255)
    )

    /// Wheat: a tan paper with deep red roses.
    static let wheat = FlowersPalette(
        background: FlowersRGB(194.0 / 255, 180.0 / 255, 135.0 / 255),
        rose: FlowersRGB(142.0 / 255, 20.0 / 255, 42.0 / 255),
        stem: FlowersRGB(41.0 / 255, 68.0 / 255, 107.0 / 255),
        line: FlowersRGB(245.0 / 255, 203.0 / 255, 192.0 / 255),
        ink: FlowersRGB(30.0 / 255, 26.0 / 255, 18.0 / 255)
    )

    /// Blush: a dusty mauve paper with dark roses.
    static let blush = FlowersPalette(
        background: FlowersRGB(200.0 / 255, 166.0 / 255, 172.0 / 255),
        rose: FlowersRGB(150.0 / 255, 24.0 / 255, 45.0 / 255),
        stem: FlowersRGB(59.0 / 255, 58.0 / 255, 106.0 / 255),
        line: FlowersRGB(246.0 / 255, 205.0 / 255, 210.0 / 255),
        ink: FlowersRGB(32.0 / 255, 19.0 / 255, 22.0 / 255)
    )

    /// Graphite: a soft black paper with grey roses.
    static let graphite = FlowersPalette(
        background: FlowersRGB(28.0 / 255, 28.0 / 255, 30.0 / 255),
        rose: FlowersRGB(183.0 / 255, 183.0 / 255, 188.0 / 255),
        stem: FlowersRGB(124.0 / 255, 134.0 / 255, 152.0 / 255),
        line: FlowersRGB(79.0 / 255, 85.0 / 255, 96.0 / 255),
        ink: FlowersRGB(245.0 / 255, 245.0 / 255, 242.0 / 255)
    )

    /// The old white theme's garden, kept for a surface that hands the style no
    /// stored choice: the picker offers Paper instead.
    static let white = FlowersPalette(
        background: FlowersRGB(1, 1, 1),
        rose: FlowersRGB(1, 59.0 / 255, 31.0 / 255),
        stem: FlowersRGB(28.0 / 255, 43.0 / 255, 143.0 / 255),
        line: FlowersRGB(1, 210.0 / 255, 196.0 / 255),
        ink: FlowersRGB(0, 0, 0)
    )
}
