import AppKit
import Foundation
import SwiftUI

// MARK: - Drawing

/// The light itself. One owner of the four looks, shared by the desktop
/// overlay and the Dashboard's preview cards, so a card cannot show something
/// the screen does not draw.
enum BeatGlowLook {
    /// The colour of the light: a hot pink that reads on both a dark desktop
    /// and the light Dashboard. It is also the fallback when the current song
    /// has no cover to take a colour from.
    static let color = Color(red: 1.00, green: 0.16, blue: 0.44)
    /// The minimum glow with no music: the effect is visible the moment it is
    /// switched on.
    static let resting = 0.16

    /// The light's colour for the current song: the album's main colour held
    /// bright for a dark desktop, or the hot pink when there is no artwork.
    @MainActor
    static func tint(for track: Track?) -> Color {
        guard let track, track.artwork != nil else { return color }
        return AlbumPalette.colors(for: track, theme: .black).accent
    }

    /// The lighter core of the glow: the tint mixed toward white.
    static func hot(for color: Color) -> Color {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else {
            return Color(red: 1.00, green: 0.76, blue: 0.87)
        }
        func lift(_ channel: CGFloat) -> Double {
            Double(channel + (1 - channel) * 0.72)
        }
        return Color(
            red: lift(rgb.redComponent),
            green: lift(rgb.greenComponent),
            blue: lift(rgb.blueComponent)
        )
    }

    /// The previews flash in time with each other so the picker reads as one
    /// row, not four separate animations.
    static func previewLevel(at time: TimeInterval) -> Double {
        let phase = time.truncatingRemainder(dividingBy: 0.72)
        return 0.25 + 0.75 * exp(-phase * 6.2)
    }

    static func draw(
        _ style: BeatGlowStyle,
        level: Double,
        notch: Bool,
        color: Color = BeatGlowLook.color,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        guard size.width > 8, size.height > 8 else { return }
        context.blendMode = .plusLighter
        let level = min(max(level, 0), 1)
        let radius = min(26, min(size.width, size.height) * 0.09)
        let hot = hot(for: color)
        switch style {
        case .rim:
            drawRim(level, notch: notch, radius: radius, color: color, hot: hot, in: &context, size: size)
        case .edges:
            drawEdges(level, radius: radius, color: color, hot: hot, in: &context, size: size)
        case .corners:
            drawCorners(level, radius: radius, color: color, hot: hot, in: &context, size: size)
        case .sides:
            drawSides(level, radius: radius, color: color, hot: hot, in: &context, size: size)
        }
    }

    // MARK: Rim

    private static func drawRim(
        _ level: Double,
        notch: Bool,
        radius: CGFloat,
        color: Color,
        hot: Color,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        let energy = 0.30 + 0.70 * level
        let rect = CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4)
        let rim = rimPath(in: rect, radius: radius, notch: notch)
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: max(4, radius * 0.55)))
            layer.opacity = 0.62 * energy
            layer.stroke(rim, with: .color(color), lineWidth: max(4, radius * 0.40))
        }
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: 2.4))
            layer.opacity = 0.92 * energy
            layer.stroke(rim, with: .color(color), lineWidth: 2.4)
        }
        context.stroke(
            rim,
            with: .color(hot.opacity(0.42 + 0.42 * level)),
            lineWidth: 1.1
        )
    }

    /// The screen's outline, with the MacBook's notch cut out of the top edge
    /// when the preview draws one. The notch is a shape of the screen, not a
    /// decoration on top of it: the line has to run down into it and back.
    static func rimPath(in rect: CGRect, radius: CGFloat, notch: Bool) -> Path {
        let corner = min(radius, min(rect.width, rect.height) / 2)
        guard notch, rect.width > 120 else {
            return Path(roundedRect: rect, cornerRadius: corner)
        }
        let notchWidth = min(rect.width * 0.16, 64)
        let notchDepth = min(rect.height * 0.10, 13)
        let notchCorner = min(3, notchDepth / 2)
        let left = rect.minX
        let right = rect.maxX
        let top = rect.minY
        let bottom = rect.maxY
        let notchLeft = rect.midX - notchWidth / 2
        let notchRight = rect.midX + notchWidth / 2
        let notchBottom = top + notchDepth

        var path = Path()
        path.move(to: CGPoint(x: left + corner, y: top))
        path.addLine(to: CGPoint(x: notchLeft, y: top))
        path.addLine(to: CGPoint(x: notchLeft, y: notchBottom - notchCorner))
        path.addQuadCurve(
            to: CGPoint(x: notchLeft + notchCorner, y: notchBottom),
            control: CGPoint(x: notchLeft, y: notchBottom)
        )
        path.addLine(to: CGPoint(x: notchRight - notchCorner, y: notchBottom))
        path.addQuadCurve(
            to: CGPoint(x: notchRight, y: notchBottom - notchCorner),
            control: CGPoint(x: notchRight, y: notchBottom)
        )
        path.addLine(to: CGPoint(x: notchRight, y: top))
        path.addLine(to: CGPoint(x: right - corner, y: top))
        path.addQuadCurve(
            to: CGPoint(x: right, y: top + corner),
            control: CGPoint(x: right, y: top)
        )
        path.addLine(to: CGPoint(x: right, y: bottom - corner))
        path.addQuadCurve(
            to: CGPoint(x: right - corner, y: bottom),
            control: CGPoint(x: right, y: bottom)
        )
        path.addLine(to: CGPoint(x: left + corner, y: bottom))
        path.addQuadCurve(
            to: CGPoint(x: left, y: bottom - corner),
            control: CGPoint(x: left, y: bottom)
        )
        path.addLine(to: CGPoint(x: left, y: top + corner))
        path.addQuadCurve(
            to: CGPoint(x: left + corner, y: top),
            control: CGPoint(x: left, y: top)
        )
        path.closeSubpath()
        return path
    }

    // MARK: Edges

    private static func drawEdges(
        _ level: Double,
        radius: CGFloat,
        color: Color,
        hot: Color,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        let energy = 0.34 + 0.66 * level
        let rect = CGRect(origin: .zero, size: size)
        let shape = Path(roundedRect: rect.insetBy(dx: 0.75, dy: 0.75), cornerRadius: radius)
        let thickness = min(size.width, size.height) * 0.32

        var inside = context
        inside.clip(to: shape)
        inside.drawLayer { layer in
            layer.addFilter(.blur(radius: min(size.width, size.height) * 0.075))
            layer.opacity = 0.46 * energy
            layer.stroke(shape, with: .color(color), lineWidth: thickness)
        }
        inside.drawLayer { layer in
            layer.addFilter(.blur(radius: 3))
            layer.opacity = 0.60 * energy
            layer.stroke(shape, with: .color(color), lineWidth: max(3, thickness * 0.14))
        }
        inside.stroke(
            shape,
            with: .color(hot.opacity(0.22 * energy)),
            lineWidth: 1
        )
    }

    // MARK: Corners

    private static func drawCorners(
        _ level: Double,
        radius: CGFloat,
        color: Color,
        hot: Color,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        let energy = 0.30 + 0.70 * level
        let shape = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: radius)
        let reach = min(size.width, size.height) * (0.46 + 0.08 * level)
        let stops = Gradient(stops: [
            .init(color: hot.opacity(0.60 * energy), location: 0),
            .init(color: color.opacity(0.42 * energy), location: 0.34),
            .init(color: color.opacity(0), location: 1)
        ])
        var inside = context
        inside.clip(to: shape)
        for corner in [
            CGPoint(x: 0, y: 0),
            CGPoint(x: size.width, y: 0),
            CGPoint(x: 0, y: size.height),
            CGPoint(x: size.width, y: size.height)
        ] {
            let circle = Path(ellipseIn: CGRect(
                x: corner.x - reach,
                y: corner.y - reach,
                width: reach * 2,
                height: reach * 2
            ))
            inside.fill(
                circle,
                with: .radialGradient(
                    stops,
                    center: corner,
                    startRadius: 0,
                    endRadius: reach
                )
            )
        }
    }

    // MARK: Sides

    private static func drawSides(
        _ level: Double,
        radius: CGFloat,
        color: Color,
        hot: Color,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        let energy = 0.34 + 0.66 * level
        let shape = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: radius)
        let band = min(size.width * 0.24, size.height * 0.85)
        let stops = Gradient(stops: [
            .init(color: color.opacity(0.78 * energy), location: 0),
            .init(color: color.opacity(0.30 * energy), location: 0.38),
            .init(color: color.opacity(0), location: 1)
        ])

        var inside = context
        inside.clip(to: shape)
        inside.fill(
            Path(CGRect(x: 0, y: 0, width: band, height: size.height)),
            with: .linearGradient(
                stops,
                startPoint: .zero,
                endPoint: CGPoint(x: band, y: 0)
            )
        )
        inside.fill(
            Path(CGRect(x: size.width - band, y: 0, width: band, height: size.height)),
            with: .linearGradient(
                stops,
                startPoint: CGPoint(x: size.width, y: 0),
                endPoint: CGPoint(x: size.width - band, y: 0)
            )
        )
        inside.drawLayer { layer in
            layer.addFilter(.blur(radius: 2.6))
            layer.opacity = 0.95 * energy
            layer.fill(
                Path(CGRect(x: 1.5, y: 0, width: 2.6, height: size.height)),
                with: .color(color)
            )
            layer.fill(
                Path(CGRect(x: size.width - 4.1, y: 0, width: 2.6, height: size.height)),
                with: .color(color)
            )
        }
        inside.fill(
            Path(CGRect(x: 2.2, y: 0, width: 0.9, height: size.height)),
            with: .color(hot.opacity(0.55 * energy))
        )
    }
}

// MARK: - Views

/// The live edge light. The panel is exactly the screen's visible frame, so
/// the light rings the area the user can actually see.
struct BeatGlowView: View {
    let style: BeatGlowStyle
    let signal: BeatSignal
    /// The album tint of the current song, or the hot pink fallback.
    var color: Color = BeatGlowLook.color
    var paused: Bool = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: paused)) { context in
            let frame = signal.sample(at: context.date.timeIntervalSinceReferenceDate)
            BeatGlowPicture(style: style, level: frame.level, color: color)
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

/// One still of the light, used by the preview cards and by the checks.
struct BeatGlowPicture: View {
    let style: BeatGlowStyle
    let level: Double
    var notch: Bool = false
    var color: Color = BeatGlowLook.color

    var body: some View {
        Canvas { context, size in
            BeatGlowLook.draw(
                style,
                level: level,
                notch: notch,
                color: color,
                in: &context,
                size: size
            )
        }
        .accessibilityHidden(true)
    }
}
