import AppKit
import Combine
import SwiftUI

/// The Wallpapers page choices: Off, the public-domain paintings from The
/// Metropolitan Museum of Art, or a free photo from Unsplash. The raw value
/// is the stored preference.
enum WallpaperChoice: String, CaseIterable, Identifiable {
    case off
    case landersPeak
    case lakeLouise
    case riverScene
    case mercedRiver
    case landscapeWithStars
    case theOxbow
    case wheatFieldWithCypresses
    case theHarvesters
    case theHarvestPontoise
    case landscapeAtSunset
    case womenPickingOlives
    case norwaySunset
    case whiteSands
    case duneSunset
    case pastelShore

    var id: String { rawValue }

    var title: String { info?.title ?? "Off" }

    /// The image file beside `CREDITS.txt`, or nil for Off.
    var file: String? { info?.file }

    /// The short line under the card's name.
    var cardCredit: String? { info?.cardCredit }

    /// The full credit under the grid: picture title, artist or photographer,
    /// and licence. Off has no credit line.
    var credit: String? { info?.credit }

    private var info: Info? {
        switch self {
        case .off:
            return nil
        case .landersPeak:
            return .painting(
                title: "Lander's Peak", file: "landers-peak.jpg",
                fullTitle: "The Rocky Mountains, Lander's Peak",
                artistAndDate: "Albert Bierstadt, 1863", cardCredit: "Bierstadt · 1863"
            )
        case .lakeLouise:
            return .painting(
                title: "Lake Louise", file: "lake-louise.jpg",
                fullTitle: "Canadian Rockies (Lake Louise)",
                artistAndDate: "Albert Bierstadt, about 1889", cardCredit: "Bierstadt · about 1889"
            )
        case .riverScene:
            return .painting(
                title: "River Scene", file: "river-scene.jpg",
                fullTitle: "River Scene",
                artistAndDate: "Asher Brown Durand, 1854", cardCredit: "Durand · 1854"
            )
        case .mercedRiver:
            return .painting(
                title: "Merced River", file: "merced-river.jpg",
                fullTitle: "Merced River, Yosemite Valley",
                artistAndDate: "Albert Bierstadt, 1866", cardCredit: "Bierstadt · 1866"
            )
        case .landscapeWithStars:
            return .painting(
                title: "Landscape with Stars", file: "landscape-with-stars.jpg",
                fullTitle: "Landscape with Stars",
                artistAndDate: "Henri-Edmond Cross, about 1905–1908", cardCredit: "Cross · 1905–08"
            )
        case .theOxbow:
            return .painting(
                title: "The Oxbow", file: "the-oxbow.jpg",
                fullTitle: "View from Mount Holyoke, Northampton, Massachusetts, after a Thunderstorm—The Oxbow",
                artistAndDate: "Thomas Cole, 1836", cardCredit: "Cole · 1836"
            )
        case .wheatFieldWithCypresses:
            return .painting(
                title: "Wheat Field with Cypresses", file: "wheat-field-with-cypresses.jpg",
                fullTitle: "Wheat Field with Cypresses",
                artistAndDate: "Vincent van Gogh, 1889", cardCredit: "Van Gogh · 1889"
            )
        case .theHarvesters:
            return .painting(
                title: "The Harvesters", file: "the-harvesters.jpg",
                fullTitle: "The Harvesters",
                artistAndDate: "Pieter Bruegel the Elder, 1565", cardCredit: "Bruegel · 1565"
            )
        case .theHarvestPontoise:
            return .painting(
                title: "The Harvest, Pontoise", file: "harvest-at-pontoise.jpg",
                fullTitle: "The Harvest, Pontoise (La Récolte, Pontoise)",
                artistAndDate: "Camille Pissarro, 1881", cardCredit: "Pissarro · 1881"
            )
        case .landscapeAtSunset:
            return .painting(
                title: "Landscape at Sunset", file: "landscape-at-sunset.jpg",
                fullTitle: "Landscape at Sunset",
                artistAndDate: "Aert van der Neer, 1650s", cardCredit: "Van der Neer · 1650s"
            )
        case .womenPickingOlives:
            return .painting(
                title: "Women Picking Olives", file: "women-picking-olives.jpg",
                fullTitle: "Women Picking Olives",
                artistAndDate: "Vincent van Gogh, 1889", cardCredit: "Van Gogh · 1889"
            )
        case .norwaySunset:
            return .photo(
                title: "Norway Sunset", file: "norway-sunset.jpg",
                photographer: "Kristaps Ungurs"
            )
        case .whiteSands:
            return .photo(
                title: "White Sands", file: "white-sands.jpg",
                photographer: "Joseph Corl"
            )
        case .duneSunset:
            return .photo(
                title: "Dune Sunset", file: "dune-sunset.jpg",
                photographer: "Philipp"
            )
        case .pastelShore:
            return .photo(
                title: "Pastel Shore", file: "pastel-shore.jpg",
                photographer: "Karl Moore"
            )
        }
    }

    private struct Info {
        let title: String
        let file: String
        let cardCredit: String
        let credit: String

        static func painting(
            title: String, file: String, fullTitle: String,
            artistAndDate: String, cardCredit: String
        ) -> Info {
            Info(
                title: title, file: file, cardCredit: cardCredit,
                credit: "\(fullTitle). \(artistAndDate). \(museum)"
            )
        }

        static func photo(title: String, file: String, photographer: String) -> Info {
            Info(
                title: title, file: file, cardCredit: photographer,
                credit: "\(title). Photo by \(photographer) on Unsplash. Unsplash License."
            )
        }

        private static let museum = "The Metropolitan Museum of Art, Open Access (CC0 1.0)."
    }
}

/// What sits over the wallpaper while a song is current: nothing, the album
/// cover, a vinyl record or a CD. The raw value is the stored preference.
enum WallpaperOverlay: String, CaseIterable, Identifiable {
    case off, album, vinyl, cd

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return "Off"
        case .album: return "Album"
        case .vinyl: return "Vinyl"
        case .cd: return "CD"
        }
    }

    var detail: String {
        switch self {
        case .off: return "Nothing over the wallpaper"
        case .album: return "Album cover over the wallpaper"
        case .vinyl: return "Vinyl record over the wallpaper"
        case .cd: return "CD over the wallpaper"
        }
    }

    var symbol: String {
        switch self {
        case .off: return "circle.slash"
        case .album: return "photo"
        case .vinyl: return "record.circle"
        case .cd: return "opticaldisc"
        }
    }
}

/// Finds the bundled wallpaper pictures, from the built app's Resources or
/// from the source tree when the checks run.
enum WallpaperLibrary {
    private static let files = WallpaperChoice.allCases.compactMap(\.file)
    private static let cache = NSCache<NSString, NSImage>()

    private static let directory: URL? = {
        var candidates: [URL] = []
        if let resources = Bundle.main.resourceURL {
            candidates.append(resources.appendingPathComponent("Wallpapers", isDirectory: true))
        }
        candidates.append(
            URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Resources/Wallpapers", isDirectory: true)
        )
        return candidates.first { candidate in
            files.allSatisfy {
                FileManager.default.fileExists(
                    atPath: candidate.appendingPathComponent($0).path
                )
            }
        }
    }()

    static func url(for choice: WallpaperChoice) -> URL? {
        guard let file = choice.file, let directory else { return nil }
        return directory.appendingPathComponent(file)
    }

    static func image(for choice: WallpaperChoice) -> NSImage? {
        guard let file = choice.file, let url = url(for: choice) else { return nil }
        if let cached = cache.object(forKey: file as NSString) { return cached }
        guard let image = NSImage(contentsOf: url) else { return nil }
        cache.setObject(image, forKey: file as NSString)
        return image
    }

    /// The credit file text beside the pictures, for the checks.
    static var creditsText: String? {
        guard let directory else { return nil }
        return try? String(
            contentsOf: directory.appendingPathComponent("CREDITS.txt"),
            encoding: .utf8
        )
    }
}

/// The wallpaper layer: the picture filled edge to edge, with the current
/// album, vinyl or CD over it when one is picked. It has no controls.
struct WallpaperView: View {
    let image: NSImage
    @ObservedObject var player: NowPlayingService
    @ObservedObject var settings: AppSettings

    var body: some View {
        let overlay = settings.wallpaperOverlay
        GeometryReader { geometry in
            ZStack {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()

                if overlay != .off, let track = player.track {
                    WallpaperNowPlaying(track: track, style: overlay)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
        .background(Color.black)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// The angle of a turning record or CD. It starts from zero, holds its angle
/// while paused, and turns on from there when music starts again.
struct DiscSpin {
    private(set) var baseAngle: Double = 0
    private var startedAt: Date?

    mutating func start(at date: Date) {
        guard startedAt == nil else { return }
        startedAt = date
    }

    mutating func pause(at date: Date) {
        guard startedAt != nil else { return }
        baseAngle = angle(at: date)
        startedAt = nil
    }

    func angle(at date: Date) -> Double {
        guard let startedAt else { return baseAngle }
        let elapsed = max(0, date.timeIntervalSince(startedAt))
        return (baseAngle + elapsed * Self.degreesPerSecond)
            .truncatingRemainder(dividingBy: 360)
    }

    private static let degreesPerSecond = 24.0
}

/// The player over the wallpaper: the sleeve, a spinning record, or a
/// spinning CD, centred on the display. It turns only while music plays.
struct WallpaperNowPlaying: View {
    let track: Track
    let style: WallpaperOverlay

    var body: some View {
        let colors = AlbumPalette.colors(for: track, theme: .black)
        let gradient = Self.coverGradient(colors)
        GeometryReader { geometry in
            let side = max(0, min(geometry.size.width, geometry.size.height) * 0.36)
            Group {
                switch style {
                case .off:
                    EmptyView()
                case .album:
                    album(side: side, gradient: gradient)
                case .vinyl:
                    SpinningDisc(playing: track.isPlaying) { angle in
                        VinylDisc(
                            artwork: track.artwork,
                            coverGradient: gradient,
                            angle: angle
                        )
                    }
                    .frame(width: side, height: side)
                case .cd:
                    SpinningDisc(playing: track.isPlaying) { angle in
                        CDDisc(
                            artwork: track.artwork,
                            coverGradient: gradient,
                            angle: angle
                        )
                    }
                    .frame(width: side, height: side)
                }
            }
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
        .accessibilityHidden(true)
    }

    private func album(side: CGFloat, gradient: LinearGradient) -> some View {
        Group {
            if let artwork = track.artwork {
                Image(nsImage: artwork)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                gradient.overlay(
                    Image(systemName: "music.note")
                        .font(.system(size: side * 0.26, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.22))
                )
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.035, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: side * 0.035, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: max(0.5, side * 0.003))
        )
        .shadow(color: .black.opacity(0.5), radius: side * 0.04, x: 0, y: side * 0.02)
    }

    private static func coverGradient(_ colors: AlbumPalette.AlbumColors) -> LinearGradient {
        let base = colors.papers.isEmpty
            ? [Color(white: 0.2), Color(white: 0.05)]
            : colors.papers
        return LinearGradient(colors: base, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Turns a record or CD at 24 degrees a second while `playing` is true, and
/// holds still on its current angle otherwise.
private struct SpinningDisc<Disc: View>: View {
    let playing: Bool
    @ViewBuilder let disc: (Double) -> Disc
    @State private var spin = DiscSpin()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !playing)) { timeline in
            disc(spin.angle(at: timeline.date))
        }
        .onAppear {
            if playing { spin.start(at: Date()) }
        }
        .onChange(of: playing) { _, isPlaying in
            if isPlaying {
                spin.start(at: Date())
            } else {
                spin.pause(at: Date())
            }
        }
    }
}

/// A compact disc: silver surface, faint colour reflections, the sleeve on
/// the label, and a centre hub and hole.
private struct CDDisc: View {
    let artwork: NSImage?
    let coverGradient: LinearGradient
    let angle: Double

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                stops: [
                                    .init(color: Color(white: 0.90), location: 0),
                                    .init(color: Color(white: 0.68), location: 0.35),
                                    .init(color: Color(white: 0.82), location: 0.62),
                                    .init(color: Color(white: 0.60), location: 0.92),
                                    .init(color: Color(white: 0.78), location: 1)
                                ],
                                center: .center,
                                startRadius: 0,
                                endRadius: side / 2
                            )
                        )
                    Circle()
                        .fill(
                            AngularGradient(
                                gradient: Gradient(colors: [
                                    Color(red: 0.55, green: 0.85, blue: 1.0).opacity(0.34),
                                    Color(red: 0.85, green: 0.62, blue: 1.0).opacity(0.24),
                                    Color(red: 1.0, green: 0.84, blue: 0.62).opacity(0.22),
                                    Color(red: 0.58, green: 1.0, blue: 0.82).opacity(0.22),
                                    Color(red: 0.55, green: 0.85, blue: 1.0).opacity(0.34)
                                ]),
                                center: .center,
                                angle: .degrees(-30)
                            )
                        )
                    Circle()
                        .strokeBorder(Color.white.opacity(0.45), lineWidth: max(0.5, side * 0.004))
                    Circle()
                        .strokeBorder(Color.black.opacity(0.18), lineWidth: max(0.5, side * 0.003))
                        .padding(side * 0.035)
                    label(diameter: side * 0.64)
                    Circle()
                        .fill(Color(white: 0.86).opacity(0.95))
                        .frame(width: side * 0.22, height: side * 0.22)
                        .overlay(
                            Circle().strokeBorder(
                                Color.white.opacity(0.6),
                                lineWidth: max(0.5, side * 0.004)
                            )
                        )
                    Circle()
                        .fill(Color(white: 0.08))
                        .frame(width: side * 0.10, height: side * 0.10)
                        .overlay(
                            Circle().strokeBorder(
                                Color.white.opacity(0.25),
                                lineWidth: 0.5
                            )
                        )
                }
                .frame(width: side, height: side)
                .rotationEffect(.degrees(angle))

                // The reflection stays still while the disc turns.
                Circle()
                    .fill(
                        AngularGradient(
                            gradient: Gradient(stops: [
                                .init(color: .white.opacity(0), location: 0.0),
                                .init(color: .white.opacity(0.22), location: 0.16),
                                .init(color: .white.opacity(0), location: 0.34),
                                .init(color: .white.opacity(0.12), location: 0.68),
                                .init(color: .white.opacity(0), location: 0.86),
                                .init(color: .white.opacity(0), location: 1.0)
                            ]),
                            center: .center,
                            angle: .degrees(-30)
                        )
                    )
                    .blendMode(.screen)
            }
            .frame(width: side, height: side)
            .shadow(color: .black.opacity(0.5), radius: side * 0.035, x: 0, y: side * 0.02)
        }
    }

    @ViewBuilder
    private func label(diameter: CGFloat) -> some View {
        Group {
            if let artwork {
                Image(nsImage: artwork)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Rectangle().fill(coverGradient)
            }
        }
        .frame(width: diameter, height: diameter)
        .clipShape(Circle())
        .overlay(
            Circle().strokeBorder(
                Color.white.opacity(0.35),
                lineWidth: max(1, diameter * 0.008)
            )
        )
    }
}

/// Owns the desktop wallpaper layer: one borderless panel per display, above
/// the system desktop picture and below the lyrics stage, Beat Glow and the
/// desktop icons. The panels ignore clicks.
@MainActor
final class WallpaperController {
    private let settings: AppSettings
    private let player: NowPlayingService
    private var windows: [NSPanel] = []
    private var cancellables: Set<AnyCancellable> = []
    private var started = false

    /// Just above the system desktop picture, just below the lyrics stage.
    nonisolated static var level: NSWindow.Level {
        NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 2)
    }

    init(settings: AppSettings, player: NowPlayingService) {
        self.settings = settings
        self.player = player
        settings.$wallpaper
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] choice in
                guard let self, self.started else { return }
                self.rebuild(choice: choice)
            }
            .store(in: &cancellables)

        // Stored in `cancellables`, so the screen-change observer goes away
        // with the controller instead of staying in NotificationCenter.
        NotificationCenter.default.publisher(
            for: NSApplication.didChangeScreenParametersNotification
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _ in
            guard let self, self.started else { return }
            self.rebuild(choice: self.settings.wallpaper)
        }
        .store(in: &cancellables)
    }

    /// Applies the stored choice once, at launch or when the page opens.
    func start() {
        guard !started else { return }
        started = true
        rebuild(choice: settings.wallpaper)
    }

    /// Removes the layer and ignores later setting changes, for the checks.
    func stop() {
        started = false
        removeWindows()
    }

    var isShowing: Bool { !windows.isEmpty }
    var frames: [NSRect] { windows.map(\.frame) }
    #if DEBUG
    var panelsForChecks: [NSPanel] { windows }
    #endif
    var ignoresMouse: Bool {
        !windows.isEmpty && windows.allSatisfy(\.ignoresMouseEvents)
    }
    var joinsAllSpaces: Bool {
        !windows.isEmpty && windows.allSatisfy {
            $0.collectionBehavior.contains(.canJoinAllSpaces)
        }
    }

    private func rebuild(choice: WallpaperChoice) {
        removeWindows()
        guard choice != .off, let image = WallpaperLibrary.image(for: choice) else { return }
        for screen in NSScreen.screens {
            let panel = makePanel(for: screen, image: image)
            panel.orderFrontRegardless()
            windows.append(panel)
        }
    }

    private func removeWindows() {
        // Closing takes each panel out of the app's window list and lets it
        // go. The array still holds it during the loop, then frees it.
        for window in windows { window.close() }
        windows.removeAll()
    }

    private func makePanel(for screen: NSScreen, image: NSImage) -> NSPanel {
        let panel = NSPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = Self.level
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .fullScreenAuxiliary,
            .ignoresCycle
        ]
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.title = "Wallpaper"
        let hosting = NSHostingView(
            rootView: WallpaperView(image: image, player: player, settings: settings)
        )
        hosting.frame = panel.contentLayoutRect
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting
        return panel
    }
}
