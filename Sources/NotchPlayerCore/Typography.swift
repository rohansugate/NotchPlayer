import AppKit
import CoreText
import SwiftUI

/// The bundled faces: Playfair Display Bold for the lyric garden, DM Mono for
/// the interface, Monoton for the Neon Title tubes, Sniglet for the soft
/// Clouds letters and Press Start 2P for the 8-bit Arcade letters. Their
/// licences and attribution sit beside the font files in `Resources/Fonts`.
enum AppTypography {
    /// The bold named instance inside Google Fonts' variable Playfair Display.
    /// Using the variable file keeps the full Latin, Latin Extended, Cyrillic
    /// and Vietnamese coverage rather than a single subset.
    static let letterName = "PlayfairDisplayRoman-Bold"
    /// The medium named instance, for the quiet Stars labels.
    static let letterMediumName = "PlayfairDisplayRoman-Medium"
    static let interfaceName = "DMMono-Regular"
    static let interfaceMediumName = "DMMono-Medium"
    /// The OFL neon face behind Neon Title. Its repeated parallel strokes read
    /// as bent glass; it has no Hebrew or Cyrillic coverage, so missing scripts
    /// fall back to the system face while the neon glow and layout stay put.
    static let neonName = "Monoton"
    /// The OFL 8-bit face. Its square pixels give Arcade its cabinet letters;
    /// the renderer adds the dark rim and hard shadow.
    static let arcadeName = "PressStart2P-Regular"
    /// The OFL puffy rounded face. Its soft, full letterforms give Clouds a
    /// cloud body without the hard pixel edge of the Arcade style.
    static let cloudName = "Sniglet-ExtraBold"

    private static let files = [
        "PlayfairDisplay-Variable.ttf",
        "DMMono-Regular.ttf",
        "DMMono-Medium.ttf",
        "Monoton-Regular.ttf",
        "Sniglet-ExtraBold.ttf",
        "PressStart2P-Regular.ttf"
    ]

    /// The first directory that holds every bundled font: the app bundle in a
    /// built app, the source tree when the checks or a render harness runs.
    private static let directory: URL? = {
        var candidates: [URL] = []
        if let resources = Bundle.main.resourceURL {
            candidates.append(resources.appendingPathComponent("Fonts", isDirectory: true))
        }
        // A plain executable (the checks, a render harness) has no Resources
        // directory; the fonts are beside the sources it was compiled from.
        candidates.append(
            URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Resources/Fonts", isDirectory: true)
        )
        return candidates.first { candidate in
            files.allSatisfy {
                FileManager.default.fileExists(
                    atPath: candidate.appendingPathComponent($0).path
                )
            }
        }
    }()

    /// Registers the process-local faces once. AppKit also sees them through
    /// `ATSApplicationFontsPath` in the app bundle; the manual registration is
    /// what makes the checks and render harnesses resolve the same faces.
    private static let registered: Void = {
        guard let directory else { return }
        for file in files {
            let url = directory.appendingPathComponent(file)
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()

    static func register() {
        _ = registered
    }

    /// The directory the faces were loaded from; the app's own bundle when
    /// running as an app. `--fontcheck` prints it so packaging can be checked.
    static var resolvedDirectory: String {
        directory?.path ?? "none"
    }

    /// True when every bundled face resolved. A missing font falls back to the
    /// system faces rather than breaking a render, but the checks require this.
    static var isAvailable: Bool {
        register()
        return NSFont(name: letterName, size: 12) != nil
            && NSFont(name: interfaceName, size: 12) != nil
            && NSFont(name: interfaceMediumName, size: 12) != nil
            && NSFont(name: neonName, size: 12) != nil
            && NSFont(name: cloudName, size: 12) != nil
            && NSFont(name: arcadeName, size: 12) != nil
            && NSFont(name: letterMediumName, size: 12) != nil
    }

    /// The garden's words: the high-contrast Playfair Display bold.
    static func letters(_ size: CGFloat) -> Font {
        register()
        return .custom(letterName, size: size)
    }

    /// The Stars Playfair option: bold for the sung word, medium for the quiet
    /// stars, both from the bundled variable file.
    static func starsPlayfair(_ size: CGFloat, bold: Bool) -> Font {
        register()
        return .custom(bold ? letterName : letterMediumName, size: size)
    }

    /// The neon tube face for Neon Title.
    static func neon(_ size: CGFloat) -> Font {
        register()
        return .custom(neonName, size: size)
    }

    /// The AppKit face used to measure the neon title without resolving it.
    static func neonNSFont(_ size: CGFloat) -> NSFont? {
        register()
        return NSFont(name: neonName, size: size)
    }

    /// The AppKit cloud face used for measuring and coverage checks.
    static func cloudNSFont(_ size: CGFloat) -> NSFont? {
        register()
        return NSFont(name: cloudName, size: size)
    }

    /// The pixel face for Arcade's style-card name.
    static func arcade(_ size: CGFloat) -> Font {
        register()
        return .custom(arcadeName, size: size)
    }

    /// The AppKit arcade face used for measuring and coverage checks.
    static func arcadeNSFont(_ size: CGFloat) -> NSFont? {
        register()
        return NSFont(name: arcadeName, size: size)
    }

    /// The interface's text: DM Mono. Its two bundled weights map SwiftUI's
    /// heavier weights onto Medium, since DM Mono ships no bolder face.
    static func interface(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        register()
        let heavy = weight == .medium || weight == .semibold || weight == .bold
            || weight == .heavy || weight == .black
        return .custom(heavy ? interfaceMediumName : interfaceName, size: size)
    }
}
