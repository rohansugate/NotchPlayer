import SwiftUI

/// The sky Clouds can sit on: a daylight gradient, the navy shadow that keeps
/// a pale body readable against it, and the ink the card's labels use. The
/// gold is what "Default" becomes there, because the theme's own blue default
/// would disappear into the sky.
struct CloudsSky {
    let zenith: Color
    let horizon: Color
    let rim: Color
    let ink: Color
    /// The labels that sit on the sky's dark top: the style name, the LOCAL
    /// and DEMO badges, and the track title. White rather than the card ink,
    /// because the navy at 40% is about 1.4:1 on the zenith.
    let chrome: Color
    /// How much of a white cloud a word keeps before it is sung. On the sky a
    /// ghost still has to sit on blue, so it keeps more of its body than it
    /// does on the black or white stage.
    let unlitOpacity: Double
    let accent: Color

    /// A summer afternoon: deeper blue overhead and paler toward the horizon,
    /// the way the reference alphabet's sky falls off behind the letters.
    var gradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: zenith, location: 0),
                .init(color: horizon, location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// The one sky, in daylight. Kept as a value rather than computed per
    /// surface so the island, the stage and the preview cannot disagree.
    static let day = CloudsSky(
        zenith: Color(red: 0.10, green: 0.38, blue: 0.75),
        horizon: Color(red: 0.45, green: 0.74, blue: 0.96),
        rim: Color(red: 0.04, green: 0.17, blue: 0.36),
        ink: Color(red: 0.04, green: 0.16, blue: 0.32),
        chrome: Color.white.opacity(0.94),
        unlitOpacity: 0.60,
        accent: Color(red: 1.00, green: 0.80, blue: 0.32)
    )
}
