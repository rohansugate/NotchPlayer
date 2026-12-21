import SwiftUI

/// The picture inside the cabinet: the CRT background, stars, sun, floor,
/// side lights, spotlights, scanlines and vignette. The cabinet chrome lives
/// in ArcadeScreen, so each file has one job.
struct ArcadeScene {
    let layout: ArcadeCabinetLayout
    let screenPath: Path

    init(layout: ArcadeCabinetLayout, screenPath: Path) {
        self.layout = layout
        self.screenPath = screenPath
    }

    private var screen: CGRect { layout.screen }
    private var horizon: CGFloat { layout.horizon }
    private var compact: Bool { layout.compact }

    func draw(in context: inout GraphicsContext) {
        drawScreenBackground(context: &context)
        drawStars(context: &context)
        drawSun(context: &context)
        drawHorizon(context: &context)
        drawGrid(context: &context)
        drawSideLights(context: &context)
        drawSpotlights(context: &context)
        drawScanlines(context: &context)
        drawVignette(context: &context)
        if compact {
            drawCompactEdge(context: &context)
        }
    }

    private func drawScreenBackground(context: inout GraphicsContext) {
        context.fill(
            screenPath,
            with: .linearGradient(
                Gradient(colors: [
                    ArcadePalette.screenTop,
                    ArcadePalette.base,
                    ArcadePalette.screenBottom
                ]),
                startPoint: CGPoint(x: screen.midX, y: screen.minY),
                endPoint: CGPoint(x: screen.midX, y: screen.maxY)
            )
        )
        // The violet bloom of a CRT warming up.
        context.fill(
            screenPath,
            with: .radialGradient(
                Gradient(colors: [
                    ArcadePalette.violet.opacity(0.40),
                    ArcadePalette.magenta.opacity(0.10),
                    .clear
                ]),
                center: CGPoint(
                    x: screen.midX,
                    y: screen.minY + screen.height * 0.08
                ),
                startRadius: 0,
                endRadius: screen.width * 0.55
            )
        )
        context.fill(
            screenPath,
            with: .radialGradient(
                Gradient(colors: [ArcadePalette.magenta.opacity(0.18), .clear]),
                center: CGPoint(x: screen.midX, y: screen.maxY),
                startRadius: 0,
                endRadius: screen.width * 0.55
            )
        )
    }

    private func drawStars(context: inout GraphicsContext) {
        var dim = Path()
        var bright = Path()
        var sparkles = Path()
        for index in 0..<72 {
            let fx = CGFloat((index * 73 + 19) % 101) / 101
            let fy = CGFloat((index * 41 + 11) % 89) / 89 * 0.62
            let x = screen.minX + fx * screen.width
            let y = screen.minY + fy * screen.height
            let side = index % 11 == 0
                ? max(1.6, screen.width * 0.0022)
                : max(0.8, screen.width * 0.0013)
            let star = CGRect(x: x, y: y, width: side, height: side)
            if index % 17 == 0 {
                let centreX = x + side * 0.5
                let centreY = y + side * 0.5
                let arm = side * 2.4
                sparkles.addRect(
                    CGRect(
                        x: centreX - arm,
                        y: centreY - side * 0.35,
                        width: arm * 2,
                        height: side * 0.7
                    )
                )
                sparkles.addRect(
                    CGRect(
                        x: centreX - side * 0.35,
                        y: centreY - arm,
                        width: side * 0.7,
                        height: arm * 2
                    )
                )
            } else if index % 7 == 0 {
                bright.addRect(star)
            } else {
                dim.addRect(star)
            }
        }
        context.fill(dim, with: .color(.white.opacity(0.42)))
        context.fill(bright, with: .color(ArcadePalette.cyan.opacity(0.75)))
        context.fill(sparkles, with: .color(.white.opacity(0.55)))
    }

    private func drawSun(context: inout GraphicsContext) {
        let radius = min(screen.width, screen.height) * (compact ? 0.11 : 0.13)
        let centre = CGPoint(x: screen.midX, y: horizon - radius * 0.10)
        let sunRect = CGRect(
            x: centre.x - radius,
            y: centre.y - radius,
            width: radius * 2,
            height: radius * 2
        )
        let sunPath = Path(ellipseIn: sunRect)
        context.fill(
            Path(
                ellipseIn: sunRect.insetBy(
                    dx: -radius * 0.45,
                    dy: -radius * 0.45
                )
            ),
            with: .radialGradient(
                Gradient(colors: [
                    ArcadePalette.accent.opacity(0.22),
                    ArcadePalette.magenta.opacity(0.10),
                    .clear
                ]),
                center: centre,
                startRadius: radius * 0.5,
                endRadius: radius * 1.6
            )
        )
        context.fill(
            sunPath,
            with: .linearGradient(
                Gradient(colors: [
                    ArcadePalette.accent,
                    Color(red: 1.0, green: 0.52, blue: 0.24),
                    ArcadePalette.magenta
                ]),
                startPoint: CGPoint(x: centre.x, y: sunRect.minY),
                endPoint: CGPoint(x: centre.x, y: sunRect.maxY)
            )
        )
        // The sun's horizontal cutouts, thicker toward the floor.
        context.drawLayer { layer in
            layer.clip(to: sunPath)
            var stripes = Path()
            for index in 0..<7 {
                let t = CGFloat(index) / 7
                let y = sunRect.minY + sunRect.height * (0.38 + t * 0.62)
                let thickness = 1.2 + t * 4.5
                stripes.addRect(
                    CGRect(
                        x: sunRect.minX,
                        y: y,
                        width: sunRect.width,
                        height: thickness
                    )
                )
            }
            layer.fill(stripes, with: .color(ArcadePalette.base.opacity(0.92)))
        }
    }

    private func drawHorizon(context: inout GraphicsContext) {
        context.fill(
            Path(
                CGRect(
                    x: screen.minX,
                    y: horizon - 12,
                    width: screen.width,
                    height: 24
                )
            ),
            with: .linearGradient(
                Gradient(colors: [
                    .clear,
                    ArcadePalette.cyan.opacity(0.30),
                    .clear
                ]),
                startPoint: CGPoint(x: screen.midX, y: horizon - 12),
                endPoint: CGPoint(x: screen.midX, y: horizon + 12)
            )
        )
        context.fill(
            Path(
                CGRect(
                    x: screen.minX,
                    y: horizon - 1.5,
                    width: screen.width,
                    height: 3
                )
            ),
            with: .color(ArcadePalette.cyan.opacity(0.90))
        )
        context.fill(
            Path(
                CGRect(
                    x: screen.minX,
                    y: horizon - 4,
                    width: screen.width,
                    height: 1
                )
            ),
            with: .color(ArcadePalette.magenta.opacity(0.55))
        )
    }

    private func drawGrid(context: inout GraphicsContext) {
        let floor = screen.maxY - horizon
        var horizontal = Path()
        for step in 0...12 {
            let t = CGFloat(step) / 12
            let y = horizon + floor * t * t
            horizontal.move(to: CGPoint(x: screen.minX, y: y))
            horizontal.addLine(to: CGPoint(x: screen.maxX, y: y))
        }
        let (magentaGlow, magentaLine) = gridShading(
            ArcadePalette.magenta,
            glow: (0.04, 0.28),
            line: (0.10, 0.85)
        )
        context.stroke(horizontal, with: magentaGlow, lineWidth: 5)
        context.stroke(horizontal, with: magentaLine, lineWidth: 1.2)

        var vertical = Path()
        for line in -10...10 {
            let ratio = CGFloat(line) / 10
            vertical.move(to: CGPoint(x: screen.midX, y: horizon))
            vertical.addLine(
                to: CGPoint(
                    x: screen.midX + ratio * screen.width * 1.55,
                    y: screen.maxY
                )
            )
        }
        let (cyanGlow, cyanLine) = gridShading(
            ArcadePalette.cyan,
            glow: (0.02, 0.25),
            line: (0.05, 0.90)
        )
        context.stroke(vertical, with: cyanGlow, lineWidth: 4)
        context.stroke(vertical, with: cyanLine, lineWidth: 1.0)

        // The floor fades into the cabinet at the bottom edge.
        context.fill(
            Path(
                CGRect(
                    x: screen.minX,
                    y: screen.maxY - floor * 0.22,
                    width: screen.width,
                    height: floor * 0.22
                )
            ),
            with: .linearGradient(
                Gradient(colors: [.clear, ArcadePalette.base.opacity(0.75)]),
                startPoint: CGPoint(
                    x: screen.midX,
                    y: screen.maxY - floor * 0.22
                ),
                endPoint: CGPoint(x: screen.midX, y: screen.maxY)
            )
        )
    }

    private func gridShading(
        _ color: Color,
        glow: (CGFloat, CGFloat),
        line: (CGFloat, CGFloat)
    ) -> (GraphicsContext.Shading, GraphicsContext.Shading) {
        let start = CGPoint(x: screen.midX, y: horizon)
        let end = CGPoint(x: screen.midX, y: screen.maxY)
        return (
            .linearGradient(
                Gradient(colors: [
                    color.opacity(glow.0),
                    color.opacity(glow.1)
                ]),
                startPoint: start,
                endPoint: end
            ),
            .linearGradient(
                Gradient(colors: [
                    color.opacity(line.0),
                    color.opacity(line.1)
                ]),
                startPoint: start,
                endPoint: end
            )
        )
    }

    private func drawSideLights(context: inout GraphicsContext) {
        let top = screen.minY + screen.height * 0.12
        drawTube(
            context: &context,
            start: CGPoint(x: screen.minX + screen.width * 0.025, y: top),
            end: CGPoint(x: screen.minX + screen.width * 0.065, y: horizon),
            color: ArcadePalette.magenta
        )
        drawTube(
            context: &context,
            start: CGPoint(x: screen.maxX - screen.width * 0.025, y: top),
            end: CGPoint(x: screen.maxX - screen.width * 0.065, y: horizon),
            color: ArcadePalette.cyan
        )
    }

    private func drawTube(
        context: inout GraphicsContext,
        start: CGPoint,
        end: CGPoint,
        color: Color
    ) {
        var tube = Path()
        tube.move(to: start)
        tube.addLine(to: end)
        context.stroke(tube, with: .color(color.opacity(0.10)), lineWidth: 9)
        context.stroke(tube, with: .color(color.opacity(0.28)), lineWidth: 4)
        context.stroke(tube, with: .color(color.opacity(0.90)), lineWidth: 1.2)
    }

    private func drawSpotlights(context: inout GraphicsContext) {
        drawSpotlight(
            context: &context,
            fromLeft: true,
            color: ArcadePalette.magenta,
            opacity: 0.14
        )
        drawSpotlight(
            context: &context,
            fromLeft: false,
            color: ArcadePalette.cyan,
            opacity: 0.12
        )
    }

    private func drawSpotlight(
        context: inout GraphicsContext,
        fromLeft: Bool,
        color: Color,
        opacity: CGFloat
    ) {
        let edgeX = fromLeft ? screen.minX : screen.maxX
        let innerX = fromLeft
            ? screen.minX + screen.width * 0.42
            : screen.maxX - screen.width * 0.42
        var beam = Path()
        beam.move(to: CGPoint(x: edgeX, y: screen.minY))
        beam.addLine(to: CGPoint(x: innerX, y: horizon))
        beam.addLine(to: CGPoint(x: edgeX, y: horizon))
        beam.closeSubpath()
        let inner = fromLeft
            ? screen.minX + screen.width * 0.30
            : screen.maxX - screen.width * 0.30
        context.fill(
            beam,
            with: .linearGradient(
                Gradient(colors: [color.opacity(opacity), .clear]),
                startPoint: CGPoint(x: edgeX, y: screen.minY),
                endPoint: CGPoint(x: inner, y: horizon)
            )
        )
    }

    private func drawScanlines(context: inout GraphicsContext) {
        var scanlines = Path()
        for y in stride(from: screen.minY, to: screen.maxY, by: 3) {
            scanlines.addRect(
                CGRect(x: screen.minX, y: y, width: screen.width, height: 1)
            )
        }
        context.fill(scanlines, with: .color(.black.opacity(0.18)))

        // A faint vertical mask, like the phosphor stripes on a CRT.
        var mask = Path()
        for x in stride(from: screen.minX, to: screen.maxX, by: 3) {
            mask.addRect(
                CGRect(x: x, y: screen.minY, width: 1, height: screen.height)
            )
        }
        context.fill(mask, with: .color(.black.opacity(0.04)))
    }

    private func drawVignette(context: inout GraphicsContext) {
        context.fill(
            screenPath,
            with: .radialGradient(
                Gradient(colors: [.clear, .black.opacity(0.55)]),
                center: CGPoint(x: screen.midX, y: screen.midY),
                startRadius: min(screen.width, screen.height) * 0.30,
                endRadius: max(screen.width, screen.height) * 0.78
            )
        )
    }

    private func drawCompactEdge(context: inout GraphicsContext) {
        context.fill(
            Path(
                CGRect(
                    x: screen.minX,
                    y: screen.minY,
                    width: screen.width,
                    height: 1.5
                )
            ),
            with: .color(ArcadePalette.cyan.opacity(0.55))
        )
    }
}
