import AppKit
import SwiftUI
import Combine

enum LyricsFolder {
    static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
        return base.appendingPathComponent("NotchPlayer/Lyrics", isDirectory: true)
    }
}

enum IslandShape: String, CaseIterable, Identifiable {
    case classic, floating

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: return "Classic"
        case .floating: return "Floating"
        }
    }

    var subtitle: String {
        switch self {
        case .classic: return "Round the notch, from the top edge"
        case .floating: return "An oval just under the top, like on iPhone"
        }
    }
}

enum CoverSize: String, CaseIterable, Identifiable {
    case big, small

    var id: String { rawValue }

    var title: String {
        switch self {
        case .big: return "Big Cover"
        case .small: return "Small Cover"
        }
    }

    /// The cover's side in the open card, in points.
    var artSide: CGFloat {
        switch self {
        case .big: return 92
        case .small: return 66
        }
    }
}

/// Which desktop the lyrics live on. The island itself stays everywhere.
enum LyricsDesktop: String, CaseIterable, Identifiable {
    /// Every desktop at once.
    case all
    /// The desktop showing on the active display.
    case follow
    /// The one desktop the user picked, kept through switching away.
    case desktop

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All desktops"
        case .follow: return "Follow the active desktop"
        case .desktop: return "One desktop"
        }
    }

    var subtitle: String {
        switch self {
        case .all: return "The lyrics show on every desktop of every display at the same time."
        case .follow: return "The lyrics move to the showing desktop on the display you use."
        case .desktop: return "The lyrics stay on the desktop you pick above."
        }
    }

    /// The window behaviour behind the choice. A window that joins every Space
    /// is unmanaged, so the pinned choice is the plain behaviour SkyLight can
    /// move between desktops.
    var collectionBehavior: NSWindow.CollectionBehavior {
        let managed: NSWindow.CollectionBehavior = [.fullScreenAuxiliary, .stationary, .ignoresCycle]
        switch self {
        case .all: return managed.union(.canJoinAllSpaces)
        case .follow: return managed.union(.moveToActiveSpace)
        case .desktop: return managed
        }
    }
}

/// The four ways Beat Glow draws its light on the screen's edges. The
/// subtitles are the picker's own words, so the card and the feature agree on
/// what each style does.
enum BeatGlowStyle: String, CaseIterable, Identifiable {
    case rim, edges, corners, sides

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rim: return "Rim"
        case .edges: return "Edges"
        case .corners: return "Corners"
        case .sides: return "Sides"
        }
    }

    var subtitle: String {
        switch self {
        case .rim: return "A line of light running round the screen"
        case .edges: return "Light along every edge"
        case .corners: return "Out of the four corners"
        case .sides: return "Smooth lines down both sides"
        }
    }
}

enum LyricsStyle: String, CaseIterable, Identifiable {
    case lines, bigWords, lens, crawl, stars, beacon, collage, flowers, neonTitle, clouds, arcade
    case terminal, newspaper, native

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lines: return "Lines"
        case .bigWords: return "Big Words"
        case .lens: return "Lens"
        case .crawl: return "Crawl"
        case .stars: return "Stars"
        case .beacon: return "Beacon"
        case .collage: return "Collage"
        case .flowers: return "Flowers"
        case .neonTitle: return "Neon Title"
        case .clouds: return "Clouds"
        case .arcade: return "Arcade"
        case .terminal: return "Terminal"
        case .newspaper: return "Newspaper Match Cut"
        case .native: return "Native Apps"
        }
    }

    var subtitle: String {
        switch self {
        case .lines: return "The line fills in, word by word."
        case .bigWords: return "One word big, the rest of the line small."
        case .lens: return "A focus that follows the voice."
        case .crawl: return "The line recedes into deep space."
        case .stars: return "Lyrics drawn as constellations."
        case .beacon: return "One word glowing at a time."
        case .collage: return "The line torn into paper slips."
        case .flowers: return "The line grows into a garden."
        case .neonTitle: return "The line lights up like a neon sign."
        case .clouds: return "The line floats in soft cloud letters."
        case .arcade: return "Pixel letters on a neon arcade screen."
        case .terminal: return "The line typed out as code."
        case .newspaper: return "The line cut into headlines on fresh newspaper pages."
        case .native: return "The line as chat bubbles, a note, and a now playing card."
        }
    }

    var symbol: String {
        switch self {
        case .lines: return "text.justify.left"
        case .bigWords: return "textformat.size.larger"
        case .lens: return "camera.filters"
        case .crawl: return "film"
        case .stars: return "sparkles"
        case .beacon: return "sparkle"
        case .collage: return "scissors"
        case .flowers: return "camera.macro"
        case .neonTitle: return "lightbulb"
        case .clouds: return "cloud"
        case .arcade: return "gamecontroller"
        case .terminal: return "terminal"
        case .newspaper: return "newspaper"
        case .native: return "bubble.left.and.bubble.right"
        }
    }

    /// The styles that paint their sung word, star or whole title in the
    /// accent colour. The other styles keep the lyric theme's ink for every
    /// word.
    var usesWordColor: Bool {
        switch self {
        case .lines, .stars, .beacon, .neonTitle, .clouds, .arcade: return true
        case .bigWords, .lens, .crawl, .collage, .flowers, .terminal, .newspaper, .native: return false
        }
    }

    /// The style that paints on the cloud sky. Arcade has its own cabinet
    /// screen and ignores the black, white and sky papers.
    var usesSky: Bool {
        self == .clouds
    }
}

/// The album-art backgrounds that can fill the desktop behind the lyric words:
/// the cover itself, the cover blurred, the cover blurred by an amount the
/// listener sets, or a vinyl record with the cover as its label, like the
/// vinyl players and lyric sites show.
enum AlbumBackground: String, CaseIterable, Identifiable {
    case cover, blur, custom, vinyl

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cover: return "Cover"
        case .blur: return "Blur"
        case .custom: return "Custom"
        case .vinyl: return "Vinyl"
        }
    }

    /// The fuller name the picker's help and accessibility label use.
    var detail: String {
        switch self {
        case .cover: return "Album cover"
        case .blur: return "Blurred album cover"
        case .custom: return "Album cover with your own blur amount"
        case .vinyl: return "Vinyl record"
        }
    }
}

/// The Desktop page's album-art background choice: Off, or one of the
/// album-art backgrounds. It is its own setting, separate from the lyrics, so
/// the art can stay on while the lyric words are switched off.
enum AlbumArtMode: String, CaseIterable, Identifiable {
    case off, cover, blur, custom, vinyl

    var id: String { rawValue }

    var title: String {
        album?.title ?? "Off"
    }

    var detail: String {
        album?.detail ?? "No album art"
    }

    /// The stored album background this choice names, or nil for Off.
    var album: AlbumBackground? {
        AlbumBackground(rawValue: rawValue)
    }
}

/// The code language the Terminal style types the line in. Every choice uses
/// the same lyric words; only the call around them and the syntax colours
/// change, so the style reads as real code in that language.
enum TerminalLanguage: String, CaseIterable, Identifiable {
    case python, java, cpp, ruby, swift

    var id: String { rawValue }

    var title: String {
        switch self {
        case .python: return "Python"
        case .java: return "Java"
        case .cpp: return "C++"
        case .ruby: return "Ruby"
        case .swift: return "Swift"
        }
    }

    var fileName: String {
        switch self {
        case .python: return "lyrics.py"
        case .java: return "Lyrics.java"
        case .cpp: return "lyrics.cpp"
        case .ruby: return "lyrics.rb"
        case .swift: return "Lyrics.swift"
        }
    }

    /// The shell line the prompt shows, so the screen names the language it
    /// is typing in.
    var command: String {
        switch self {
        case .python: return "python \(fileName)"
        case .java: return "javac \(fileName) && java Lyrics"
        case .cpp: return "g++ \(fileName) -o lyrics && ./lyrics"
        case .ruby: return "ruby \(fileName)"
        case .swift: return "swift \(fileName)"
        }
    }

    /// The call that wraps the sung words: the keyword, the opening
    /// punctuation before the string, and the closing punctuation after it.
    var keyword: String {
        switch self {
        case .python, .swift: return "print"
        case .java: return "System.out.println"
        case .cpp: return "std::cout"
        case .ruby: return "puts"
        }
    }

    var opener: String {
        switch self {
        case .python, .java, .swift: return "(\""
        case .cpp: return " << \""
        case .ruby: return " \""
        }
    }

    var closer: String {
        switch self {
        case .python, .swift: return "\")"
        case .java: return "\");"
        case .cpp: return "\" << std::endl;"
        case .ruby: return "\""
        }
    }
}

/// The colour a sung word takes in Lines, Stars, Beacon, Neon Title, Arcade
/// and Clouds. Default follows the lyric theme, Album samples the cover, and
/// the presets are picked to stay legible on both the black and white stages.
enum LyricAccent: String, CaseIterable, Identifiable {
    case theme, album, red, orange, yellow, green, blue, purple, pink

    var id: String { rawValue }

    var title: String {
        switch self {
        case .theme: return "Default"
        case .album: return "Album"
        case .red: return "Red"
        case .orange: return "Orange"
        case .yellow: return "Yellow"
        case .green: return "Green"
        case .blue: return "Blue"
        case .purple: return "Purple"
        case .pink: return "Pink"
        }
    }

    /// The colour a surface actually draws. Default is normally the theme's
    /// ink; Neon Title gives Default its own neon colour so it has a lit sign
    /// to draw and a choice distinct from Album. Clouds turns Default into a
    /// warm gold on its sky, and Arcade uses coin yellow on its cabinet.
    func resolved(
        style: LyricsStyle,
        theme: LyricsTheme,
        album: Color,
        sky: CloudsSky? = nil
    ) -> Color {
        // Native Apps tints its now playing card from the album whatever
        // word colour was picked for the other styles, so the card always
        // matches the song.
        if style == .native { return album }
        if style.usesSky && self == .theme, let sky {
            return sky.accent
        }
        // Arcade always sits on its dark cabinet, so its Default is coin
        // yellow and every preset uses the bright-on-black variant even when
        // the player's other lyrics are on the white stage.
        if style == .arcade {
            if self == .theme { return ArcadePalette.accent }
            return resolved(theme: .black, album: album)
        }
        if style == .neonTitle && self == .theme {
            return theme == .black
                ? Color(red: 1.00, green: 0.18, blue: 0.62)
                : Color(red: 0.52, green: 0.10, blue: 0.95)
        }
        if style.usesSky && self == .theme {
            return theme == .black
                ? Color(red: 0.38, green: 0.70, blue: 1.00)
                : Color(red: 0.06, green: 0.28, blue: 0.56)
        }
        return resolved(theme: theme, album: album)
    }

    /// The theme-and-album resolution used by every style that has no
    /// style-specific default.
    func resolved(theme: LyricsTheme, album: Color) -> Color {
        switch self {
        case .theme:
            return theme.foreground
        case .album:
            return album
        case .red:
            return theme == .black
                ? Color(red: 1.00, green: 0.34, blue: 0.38)
                : Color(red: 0.74, green: 0.08, blue: 0.14)
        case .orange:
            return theme == .black
                ? Color(red: 1.00, green: 0.64, blue: 0.28)
                : Color(red: 0.68, green: 0.31, blue: 0.03)
        case .yellow:
            return theme == .black
                ? Color(red: 1.00, green: 0.82, blue: 0.36)
                : Color(red: 0.50, green: 0.38, blue: 0.00)
        case .green:
            return theme == .black
                ? Color(red: 0.33, green: 0.87, blue: 0.48)
                : Color(red: 0.07, green: 0.47, blue: 0.23)
        case .blue:
            return theme == .black
                ? Color(red: 0.40, green: 0.66, blue: 1.00)
                : Color(red: 0.09, green: 0.30, blue: 0.83)
        case .purple:
            return theme == .black
                ? Color(red: 0.75, green: 0.53, blue: 0.99)
                : Color(red: 0.47, green: 0.12, blue: 0.78)
        case .pink:
            return theme == .black
                ? Color(red: 1.00, green: 0.55, blue: 0.76)
                : Color(red: 0.72, green: 0.08, blue: 0.34)
        }
    }
}

/// The face the Stars labels take. Rounded is the system rounded face the
/// style began with, Serif is New York, and Playfair is the bundled display
/// serif that also dresses the lyric garden.
enum StarsFont: String, CaseIterable, Identifiable {
    case rounded, serif, playfair

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rounded: return "Rounded"
        case .serif: return "Serif"
        case .playfair: return "Playfair"
        }
    }
}

enum LyricsTheme: String, CaseIterable, Identifiable {
    case black, white

    var id: String { rawValue }

    var title: String {
        switch self {
        case .black: return "Black"
        case .white: return "White"
        }
    }

    var background: Color {
        switch self {
        case .black: return .black
        case .white: return .white
        }
    }

    var foreground: Color {
        switch self {
        case .black: return .white
        case .white: return .black
        }
    }
}

/// Where Clouds paints: on the lyric theme's black or white, or on its own
/// sky. The choice is stored rather than derived, so switching to another
/// style and back keeps the sky the listener picked.
enum CloudsBackdrop: String {
    case theme, sky
}

/// The three stages Clouds can sit on. Black and White are the shared lyric
/// theme; Sky is Clouds' own backdrop.
enum CloudsStage: String, CaseIterable, Identifiable {
    case black, white, sky

    var id: String { rawValue }

    var title: String {
        switch self {
        case .black: return "Black"
        case .white: return "White"
        case .sky: return "Sky"
        }
    }
}

/// The Dashboard's own colour, separate from the lyric theme: the window can
/// stay system gray, be forced dark or light, or take a wash from the cover of
/// the track that is playing.
enum DashboardColor: String, CaseIterable, Identifiable {
    case gray, black, white, album

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gray: return "Gray"
        case .black: return "Black"
        case .white: return "White"
        case .album: return "Album"
        }
    }

}

// MARK: - Sound

/// The five bands of the Sound page, low to high. The frequencies are the
/// centres of the peaking filters the engine runs, not just labels.
enum EqualizerBand: Int, CaseIterable, Identifiable {
    case sub, low, mid, presence, air

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .sub: return "Sub"
        case .low: return "Low"
        case .mid: return "Mid"
        case .presence: return "Presence"
        case .air: return "Air"
        }
    }

    /// The centre frequency of the band, in hertz.
    var frequency: Double {
        switch self {
        case .sub: return 60
        case .low: return 250
        case .mid: return 1_000
        case .presence: return 4_000
        case .air: return 12_000
        }
    }

    var frequencyLabel: String {
        switch self {
        case .sub: return "60 Hz"
        case .low: return "250 Hz"
        case .mid: return "1 kHz"
        case .presence: return "4 kHz"
        case .air: return "12 kHz"
        }
    }

    /// The one-line explanation the page uses under the bands.
    var detail: String {
        switch self {
        case .sub: return "the deep bass you feel"
        case .low: return "its warmth"
        case .mid: return "voices and guitars"
        case .presence: return "how close a voice sounds"
        case .air: return "the sparkle at the very top"
        }
    }
}

/// The starting points above the bands. A preset is only a set of five gains;
/// moving any band turns the selection into Custom.
enum EqualizerPreset: String, CaseIterable, Identifiable {
    case flat, bass, vocal, bright, warm

    var id: String { rawValue }

    var title: String {
        switch self {
        case .flat: return "Flat"
        case .bass: return "Bass"
        case .vocal: return "Vocal"
        case .bright: return "Bright"
        case .warm: return "Warm"
        }
    }

    var gains: [Double] {
        switch self {
        case .flat: return [0, 0, 0, 0, 0]
        case .bass: return [7, 4, 0, -1, 0]
        case .vocal: return [-3, -1, 3, 4, 1]
        case .bright: return [0, 0, 1, 4, 7]
        case .warm: return [3, 4, 1, -2, -2]
        }
    }
}

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    private enum Key {
        static let shape = "np.islandShape"
        static let cover = "np.coverSize"
        static let desktop = "np.lyricsDesktop"
        static let desktopSpace = "np.lyricsDesktopSpace"
        static let style = "np.lyricsStyle"
        static let lyricAccent = "np.lyricAccent"
        static let starsFont = "np.starsFont"
        static let theme = "np.lyricsTheme"
        static let albumBackground = "np.albumBackground"
        static let albumBlur = "np.albumBlur"
        static let wallpaper = "np.wallpaper"
        static let wallpaperOverlay = "np.wallpaperOverlay"
        static let flowersBackdrop = "np.flowersBackdrop"
        static let cloudsBackdrop = "np.cloudsBackdrop"
        static let lyricOffset = "np.lyricOffset"
        static let desktopLyrics = "np.showLyricsOnDesktop"
        static let lyricsFolder = "np.lyricsFolder"
        static let apiBase = "np.apiBase"
        static let dashboardColor = "np.dashboardColor"
        static let equalizerEnabled = "np.equalizerEnabled"
        static let equalizerPreset = "np.equalizerPreset"
        static let equalizerBands = "np.equalizerBands"
        static let equalizerPreamp = "np.equalizerPreamp"
        static let beatGlow = "np.beatGlowEnabled"
        static let beatGlowStyle = "np.beatGlowStyle"
        static let terminalLanguage = "np.terminalLanguage"
        static let headphonesMoment = "np.headphonesMoment"
        static let headphonePlayerStyle = "np.headphonePlayerStyle"
        static let keyShortcuts = "np.keyShortcuts"
    }

    @Published var islandShape: IslandShape {
        didSet { defaults.set(islandShape.rawValue, forKey: Key.shape) }
    }

    @Published var coverSize: CoverSize {
        didSet { defaults.set(coverSize.rawValue, forKey: Key.cover) }
    }

    @Published var lyricsDesktop: LyricsDesktop {
        didSet { defaults.set(lyricsDesktop.rawValue, forKey: Key.desktop) }
    }

    /// The desktop the pinned choice keeps the lyrics on, as its Space id, so a
    /// desktop on a second display can be picked just as well.
    @Published var pinnedSpace: UInt64 {
        didSet { defaults.set(String(pinnedSpace), forKey: Key.desktopSpace) }
    }

    @Published var lyricsStyle: LyricsStyle {
        didSet { defaults.set(lyricsStyle.rawValue, forKey: Key.style) }
    }

    @Published var lyricAccent: LyricAccent {
        didSet { defaults.set(lyricAccent.rawValue, forKey: Key.lyricAccent) }
    }

    @Published var starsFont: StarsFont {
        didSet { defaults.set(starsFont.rawValue, forKey: Key.starsFont) }
    }

    @Published var lyricsTheme: LyricsTheme {
        didSet { defaults.set(lyricsTheme.rawValue, forKey: Key.theme) }
    }

    /// The Desktop page's album-art choice. It is its own setting, separate
    /// from the lyric theme, so the art can stay on while the lyric words are
    /// switched off.
    @Published var albumArtMode: AlbumArtMode {
        didSet {
            if let album = albumArtMode.album {
                defaults.set(album.rawValue, forKey: Key.albumBackground)
            } else {
                defaults.removeObject(forKey: Key.albumBackground)
            }
        }
    }

    /// The album background that draws, or nil when the choice is Off.
    var albumBackground: AlbumBackground? { albumArtMode.album }

    /// The desktop wallpaper layer: Off, or one of the bundled pictures.
    @Published var wallpaper: WallpaperChoice {
        didSet { defaults.set(wallpaper.rawValue, forKey: Key.wallpaper) }
    }

    /// What shows over the wallpaper while a song is current: nothing, the
    /// album cover, a vinyl record, or a CD.
    @Published var wallpaperOverlay: WallpaperOverlay {
        didSet { defaults.set(wallpaperOverlay.rawValue, forKey: Key.wallpaperOverlay) }
    }

    /// How soft the Custom album art background is, in percent from 0 (sharp)
    /// to 100 (softest). One owner clamps it, so the slider, the stored value
    /// and the backdrop always agree.
    @Published var albumBlur: Double {
        didSet {
            let value = Self.clampedAlbumBlur(albumBlur)
            if value != albumBlur {
                albumBlur = value
                return
            }
            defaults.set(value, forKey: Key.albumBlur)
        }
    }

    nonisolated static let albumBlurRange: ClosedRange<Double> = 0...100
    nonisolated static let albumBlurDefault: Double = 50

    /// The blur amount snapped to a whole percent and kept inside the range.
    nonisolated static func clampedAlbumBlur(_ value: Double) -> Double {
        guard value.isFinite else { return albumBlurDefault }
        let snapped = value.rounded()
        return min(max(snapped, albumBlurRange.lowerBound), albumBlurRange.upperBound)
    }

    /// The Dashboard window's own colour, so the player's window can follow
    /// the music without changing the lyrics' black or white stage.
    @Published var dashboardColor: DashboardColor {
        didSet { defaults.set(dashboardColor.rawValue, forKey: Key.dashboardColor) }
    }

    /// The equalizer is opt-in: no process tap is made until this is true, so
    /// Music and Spotify are never silenced just for opening the page.
    @Published var equalizerEnabled: Bool {
        didSet { defaults.set(equalizerEnabled, forKey: Key.equalizerEnabled) }
    }

    /// The five gains in dB, low to high. The selected preset is nil for a
    /// custom curve; Flat is a real preset rather than an empty selection.
    @Published private(set) var equalizerBands: [Double] {
        didSet {
            defaults.set(equalizerBands, forKey: Key.equalizerBands)
            if let preset = equalizerPreset, preset.gains != equalizerBands {
                equalizerPreset = nil
            }
        }
    }

    @Published private(set) var equalizerPreset: EqualizerPreset? {
        didSet { defaults.set(equalizerPreset?.rawValue ?? "custom", forKey: Key.equalizerPreset) }
    }

    /// Beat Glow is opt-in like the equalizer: no process tap is made until
    /// this is true, so the app never asks for system audio just by opening.
    @Published var beatGlowEnabled: Bool {
        didSet { defaults.set(beatGlowEnabled, forKey: Key.beatGlow) }
    }

    @Published var beatGlowStyle: BeatGlowStyle {
        didSet { defaults.set(beatGlowStyle.rawValue, forKey: Key.beatGlowStyle) }
    }

    /// Whether a new pair of headphones shows in the island for a moment.
    @Published var headphonesMoment: Bool {
        didSet { defaults.set(headphonesMoment, forKey: Key.headphonesMoment) }
    }

    /// How headphones show in the open player: a turning 360° model or an icon.
    @Published var headphonePlayerStyle: HeadphonePlayerStyle {
        didSet { defaults.set(headphonePlayerStyle.rawValue, forKey: Key.headphonePlayerStyle) }
    }

    /// The code language the Terminal style types the line in. Only that
    /// style reads it, so the other styles are untouched by the choice.
    @Published var terminalLanguage: TerminalLanguage {
        didSet { defaults.set(terminalLanguage.rawValue, forKey: Key.terminalLanguage) }
    }

    /// The global keyboard shortcuts, one combo for each action that has one.
    /// One combo runs one action, so `setShortcut` moves a combo rather than
    /// leaving two rows on the same keys.
    @Published private(set) var keyShortcuts: [KeyAction: KeyShortcut] {
        didSet {
            let encoded = Dictionary(
                uniqueKeysWithValues: keyShortcuts.map { ($0.key.rawValue, $0.value) }
            )
            if let data = try? JSONEncoder().encode(encoded) {
                defaults.set(data, forKey: Key.keyShortcuts)
            }
        }
    }

    func shortcut(for action: KeyAction) -> KeyShortcut? {
        keyShortcuts[action]
    }

    /// Sets or clears one action's shortcut. A combo already used by another
    /// row moves to this one. A combo without Command, Option or Control is
    /// refused, so ordinary typing is never taken from other apps.
    func setShortcut(_ shortcut: KeyShortcut?, for action: KeyAction) {
        var next = keyShortcuts
        if let shortcut {
            guard shortcut.isAllowed else { return }
            for (other, existing) in next where other != action
                && existing.sameCombination(as: shortcut) {
                next.removeValue(forKey: other)
            }
            next[action] = shortcut
        } else {
            next.removeValue(forKey: action)
        }
        if next != keyShortcuts {
            keyShortcuts = next
        }
    }

    func resetKeyShortcuts() {
        if keyShortcuts != KeyAction.defaultShortcuts {
            keyShortcuts = KeyAction.defaultShortcuts
        }
    }

    /// Headroom in dB, from -12 to 0. The one owner clamps it, so a persisted
    /// value and a slider value cannot disagree about the range.
    @Published var equalizerPreamp: Double {
        didSet {
            let value = Self.clampedEqualizerPreamp(equalizerPreamp)
            if value != equalizerPreamp {
                equalizerPreamp = value
                return
            }
            defaults.set(value, forKey: Key.equalizerPreamp)
        }
    }

    nonisolated static func clampedEqualizerGain(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, -12), 12)
    }

    nonisolated static func clampedEqualizerPreamp(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        let snapped = (value * 2).rounded() / 2
        return min(max(snapped, -12), 0)
    }

    func setEqualizerGain(_ gain: Double, for band: EqualizerBand) {
        var bands = equalizerBands
        bands[band.rawValue] = Self.clampedEqualizerGain(gain)
        equalizerBands = bands
    }

    func applyEqualizerPreset(_ preset: EqualizerPreset) {
        // Preset first, then gains: the bands' didSet sees a matching curve and
        // leaves the pill selected.
        equalizerPreset = preset
        equalizerBands = preset.gains.map(Self.clampedEqualizerGain)
    }

    func resetEqualizer() {
        equalizerPreamp = 0
        applyEqualizerPreset(.flat)
    }

    /// The garden paper for the Flowers style. It is its own choice rather than
    /// the lyric theme: the style has ten papers and a cover match.
    @Published var flowersBackdrop: FlowersBackdrop {
        didSet { defaults.set(flowersBackdrop.rawValue, forKey: Key.flowersBackdrop) }
    }

    /// The Clouds backdrop. Only that style reads it, and only its stage
    /// picker writes it, so the other ten styles are untouched by the sky.
    @Published var cloudsBackdrop: CloudsBackdrop {
        didSet { defaults.set(cloudsBackdrop.rawValue, forKey: Key.cloudsBackdrop) }
    }

    /// The stage the Clouds row shows. The picker offers one list, so the
    /// black and white segments write the shared lyric theme and the sky
    /// segment writes the sky backdrop; the getter reads the same pair back.
    var cloudsStage: CloudsStage {
        get {
            guard lyricsStyle.usesSky, cloudsBackdrop == .sky else {
                return lyricsTheme == .black ? .black : .white
            }
            return .sky
        }
        set {
            switch newValue {
            case .black:
                cloudsBackdrop = .theme
                lyricsTheme = .black
            case .white:
                cloudsBackdrop = .theme
                lyricsTheme = .white
            case .sky:
                cloudsBackdrop = .sky
            }
        }
    }

    /// The stored offset, behind the one owner that clamps it.
    private var storedLyricOffset: Double = 0

    /// A shift added to the lyric clock, in seconds: a stream whose progress
    /// runs late is lined up by moving the words rather than the player.
    /// One owner clamps it, so no observer ever re-enters itself.
    var lyricOffset: Double {
        get { storedLyricOffset }
        set {
            let value = Self.clampedLyricOffset(newValue)
            guard value != storedLyricOffset else { return }
            objectWillChange.send()
            storedLyricOffset = value
            defaults.set(value, forKey: Key.lyricOffset)
        }
    }

    /// The offset snapped to one step and kept inside the range, so the menu,
    /// the settings and a value read back from disk all name one clock. A
    /// value that is not a number shows no shift rather than crashing.
    nonisolated static func clampedLyricOffset(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        let steps = (value / LyricTiming.offsetStep).rounded()
        let snapped = steps * LyricTiming.offsetStep
        return min(
            max(snapped, LyricTiming.offsetRange.lowerBound),
            LyricTiming.offsetRange.upperBound
        )
    }

    @Published var showLyricsOnDesktop: Bool {
        didSet { defaults.set(showLyricsOnDesktop, forKey: Key.desktopLyrics) }
    }

    /// Imported lyrics live here, next to the app's own data.
    @Published var lyricsFolder: String {
        didSet { defaults.set(lyricsFolder, forKey: Key.lyricsFolder) }
    }

    @Published var apiBase: String {
        didSet { defaults.set(apiBase, forKey: Key.apiBase) }
    }

    /// Not persisted: whether the Dashboard window is actually on screen, so
    /// the lyric preview can stop animating when nobody is looking at it.
    @Published var dashboardVisible = false
    /// Not persisted: whether the desktop lyric stage is on screen. A hidden
    /// stage must stop its timeline or it renders at 30 fps for nothing.
    @Published var stageVisible = false

    private init() {
        // The desktop choice first lived on the island, and then counted from
        // 1; neither key is read again.
        defaults.removeObject(forKey: "np.islandDesktop")
        defaults.removeObject(forKey: "np.lyricsDesktopNumber")
        islandShape = IslandShape(rawValue: defaults.string(forKey: Key.shape) ?? "") ?? .classic
        coverSize = CoverSize(rawValue: defaults.string(forKey: Key.cover) ?? "") ?? .small
        lyricsDesktop = LyricsDesktop(rawValue: defaults.string(forKey: Key.desktop) ?? "") ?? .all
        pinnedSpace = UInt64(defaults.string(forKey: Key.desktopSpace) ?? "") ?? 0
        lyricsStyle = LyricsStyle(rawValue: defaults.string(forKey: Key.style) ?? "") ?? .lines
        lyricAccent = LyricAccent(rawValue: defaults.string(forKey: Key.lyricAccent) ?? "") ?? .theme
        starsFont = StarsFont(rawValue: defaults.string(forKey: Key.starsFont) ?? "") ?? .rounded
        let theme = LyricsTheme(rawValue: defaults.string(forKey: Key.theme) ?? "") ?? .black
        lyricsTheme = theme
        albumArtMode = AlbumArtMode(
            rawValue: defaults.string(forKey: Key.albumBackground) ?? ""
        ) ?? .off
        albumBlur = Self.clampedAlbumBlur(
            defaults.object(forKey: Key.albumBlur) as? Double ?? Self.albumBlurDefault
        )
        wallpaper = WallpaperChoice(rawValue: defaults.string(forKey: Key.wallpaper) ?? "") ?? .off
        wallpaperOverlay = WallpaperOverlay(
            rawValue: defaults.string(forKey: Key.wallpaperOverlay) ?? ""
        ) ?? .off
        dashboardColor = DashboardColor(rawValue: defaults.string(forKey: Key.dashboardColor) ?? "") ?? .gray
        // A white-theme listener keeps a light garden on first launch; after
        // that the Flowers picker owns this choice.
        flowersBackdrop = FlowersBackdrop(rawValue: defaults.string(forKey: Key.flowersBackdrop) ?? "")
            ?? (theme == .white ? .paper : .noir)
        cloudsBackdrop = CloudsBackdrop(rawValue: defaults.string(forKey: Key.cloudsBackdrop) ?? "") ?? .theme
        terminalLanguage = TerminalLanguage(
            rawValue: defaults.string(forKey: Key.terminalLanguage) ?? ""
        ) ?? .python
        if let data = defaults.data(forKey: Key.keyShortcuts),
           let stored = try? JSONDecoder().decode([String: KeyShortcut].self, from: data) {
            var loaded: [KeyAction: KeyShortcut] = [:]
            for (raw, shortcut) in stored {
                guard let action = KeyAction(rawValue: raw), shortcut.isAllowed else { continue }
                loaded[action] = shortcut
            }
            keyShortcuts = loaded
        } else {
            keyShortcuts = KeyAction.defaultShortcuts
        }
        storedLyricOffset = Self.clampedLyricOffset(defaults.object(forKey: Key.lyricOffset) as? Double ?? 0)
        showLyricsOnDesktop = defaults.object(forKey: Key.desktopLyrics) as? Bool ?? true
        lyricsFolder = defaults.string(forKey: Key.lyricsFolder) ?? LyricsFolder.defaultURL.path
        apiBase = defaults.string(forKey: Key.apiBase) ?? "http://127.0.0.1:8787"

        equalizerEnabled = defaults.object(forKey: Key.equalizerEnabled) as? Bool ?? false
        beatGlowEnabled = defaults.object(forKey: Key.beatGlow) as? Bool ?? false
        beatGlowStyle = BeatGlowStyle(rawValue: defaults.string(forKey: Key.beatGlowStyle) ?? "") ?? .rim
        headphonesMoment = defaults.object(forKey: Key.headphonesMoment) as? Bool ?? true
        headphonePlayerStyle = HeadphonePlayerStyle(
            rawValue: defaults.string(forKey: Key.headphonePlayerStyle) ?? ""
        ) ?? .turning
        let rawBands = defaults.array(forKey: Key.equalizerBands) as? [Double]
            ?? EqualizerPreset.flat.gains
        let bands = EqualizerBand.allCases.map { band -> Double in
            let value = rawBands.indices.contains(band.rawValue) ? rawBands[band.rawValue] : 0
            return Self.clampedEqualizerGain(value)
        }
        let storedPreset = defaults.string(forKey: Key.equalizerPreset)
        if let storedPreset, let preset = EqualizerPreset(rawValue: storedPreset),
           preset.gains == bands {
            equalizerPreset = preset
        } else if storedPreset == nil, bands == EqualizerPreset.flat.gains {
            equalizerPreset = .flat
        } else {
            equalizerPreset = nil
        }
        equalizerBands = bands
        equalizerPreamp = Self.clampedEqualizerPreamp(
            defaults.object(forKey: Key.equalizerPreamp) as? Double ?? 0
        )
    }
}
