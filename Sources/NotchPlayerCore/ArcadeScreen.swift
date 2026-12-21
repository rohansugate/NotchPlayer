import SwiftUI

/// The Arcade cabinet's colours. They live outside the view so the settings,
/// the Dashboard and the checks can name a colour without depending on a
/// SwiftUI view.
enum ArcadePalette {
    /// The dark screen behind the words.
    static let base = Color(red: 0.035, green: 0.02, blue: 0.10)
    /// The cabinet's plastic shell.
    static let bezel = Color(red: 0.055, green: 0.045, blue: 0.10)
    /// The coin-yellow accent.
    static let accent = Color(red: 1.00, green: 0.84, blue: 0.28)
    static let cyan = Color(red: 0.22, green: 0.93, blue: 1.00)
    static let magenta = Color(red: 1.00, green: 0.24, blue: 0.72)
    static let violet = Color(red: 0.55, green: 0.20, blue: 1.00)
    /// The red joystick ball and fire button.
    static let hot = Color(red: 1.00, green: 0.36, blue: 0.20)
    static let screenTop = Color(red: 0.10, green: 0.04, blue: 0.26)
    static let screenBottom = Color(red: 0.015, green: 0.008, blue: 0.05)
}

/// The cabinet's measurements for one canvas size. One owner for the bezel,
/// marquee, screen and panel, so every drawing step uses the same frame.
struct ArcadeCabinetLayout {
    let rect: CGRect
    let compact: Bool
    let bezel: CGFloat
    let marquee: CGFloat
    let panel: CGFloat
    let corner: CGFloat
    let screen: CGRect

    init(size: CGSize) {
        rect = CGRect(origin: .zero, size: size)
        compact = size.width < 520 || size.height < 260
        bezel = compact
            ? max(4, min(10, min(size.width, size.height) * 0.035))
            : max(10, min(30, min(size.width, size.height) * 0.045))
        marquee = compact ? min(18, size.height * 0.09) : size.height * 0.095
        panel = compact ? min(16, size.height * 0.08) : size.height * 0.085
        corner = compact ? 8 : 16
        screen = CGRect(
            x: bezel,
            y: bezel + marquee,
            width: size.width - bezel * 2,
            height: size.height - bezel * 2 - marquee - panel
        )
    }

    var isDrawable: Bool {
        rect.width > 2 && rect.height > 2
            && screen.width > 0 && screen.height > 0
    }

    var screenPath: Path {
        Path(roundedRect: screen, cornerRadius: corner)
    }

    var marqueeRect: CGRect {
        CGRect(
            x: bezel,
            y: bezel,
            width: rect.width - bezel * 2,
            height: marquee
        )
    }

    var panelRect: CGRect {
        CGRect(
            x: bezel,
            y: rect.height - bezel - panel,
            width: rect.width - bezel * 2,
            height: panel
        )
    }

    var horizon: CGFloat {
        screen.minY + screen.height * (compact ? 0.85 : 0.68)
    }
}

/// A retro arcade cabinet. The screen is a CRT with a starfield, a striped
/// sun, a neon perspective floor, side lights and glass glare. A full-size
/// cabinet also gets a lit marquee, score labels and a control panel with a
/// joystick, buttons and an INSERT COIN prompt. The island card and the
/// Dashboard preview use the compact screen so the words keep their room.
struct ArcadeScreen: View {
    var body: some View {
        Canvas { context, size in
            let layout = ArcadeCabinetLayout(size: size)
            guard layout.isDrawable else { return }

            drawCabinet(context: &context, layout: layout)
            let screenPath = layout.screenPath
            context.drawLayer { layer in
                layer.clip(to: screenPath)
                ArcadeScene(layout: layout, screenPath: screenPath).draw(in: &layer)
            }
            drawGlass(
                context: &context,
                layout: layout,
                screenPath: screenPath
            )
            drawMarquee(context: &context, layout: layout)
            drawPanel(context: &context, layout: layout)
            if !layout.compact {
                drawScore(context: &context, layout: layout)
            }
            drawBezelDetails(context: &context, layout: layout)
        }
    }

    // MARK: - Cabinet

    private func drawCabinet(
        context: inout GraphicsContext,
        layout: ArcadeCabinetLayout
    ) {
        let cabinetPath = Path(layout.rect)
        context.fill(
            cabinetPath,
            with: .linearGradient(
                Gradient(colors: [
                    Color(red: 0.12, green: 0.10, blue: 0.18),
                    ArcadePalette.bezel,
                    Color(red: 0.02, green: 0.015, blue: 0.05)
                ]),
                startPoint: .zero,
                endPoint: CGPoint(x: layout.rect.width, y: layout.rect.height)
            )
        )
        // A soft sheen across the top of the shell.
        context.fill(
            cabinetPath,
            with: .radialGradient(
                Gradient(colors: [Color.white.opacity(0.07), .clear]),
                center: CGPoint(x: layout.rect.midX, y: 0),
                startRadius: 0,
                endRadius: max(layout.rect.width, layout.rect.height) * 0.65
            )
        )
    }

    // MARK: - Glass

    private func drawGlass(
        context: inout GraphicsContext,
        layout: ArcadeCabinetLayout,
        screenPath: Path
    ) {
        let screen = layout.screen
        context.drawLayer { layer in
            layer.clip(to: screenPath)
            var streak = Path()
            streak.move(
                to: CGPoint(
                    x: screen.minX - screen.width * 0.10,
                    y: screen.minY + screen.height * 0.02
                )
            )
            streak.addLine(
                to: CGPoint(
                    x: screen.minX + screen.width * 0.55,
                    y: screen.minY - screen.height * 0.10
                )
            )
            streak.addLine(
                to: CGPoint(
                    x: screen.minX + screen.width * 0.78,
                    y: screen.minY - screen.height * 0.10
                )
            )
            streak.addLine(
                to: CGPoint(
                    x: screen.minX + screen.width * 0.12,
                    y: screen.minY + screen.height * 0.38
                )
            )
            streak.closeSubpath()
            layer.fill(
                streak,
                with: .linearGradient(
                    Gradient(colors: [
                        .white.opacity(0.10),
                        .white.opacity(0.02),
                        .clear
                    ]),
                    startPoint: CGPoint(x: screen.minX, y: screen.minY),
                    endPoint: CGPoint(x: screen.maxX, y: screen.maxY)
                )
            )

            var thin = Path()
            thin.move(
                to: CGPoint(
                    x: screen.minX + screen.width * 0.62,
                    y: screen.minY
                )
            )
            thin.addLine(
                to: CGPoint(
                    x: screen.minX + screen.width * 0.72,
                    y: screen.minY
                )
            )
            thin.addLine(
                to: CGPoint(
                    x: screen.minX + screen.width * 0.38,
                    y: screen.maxY
                )
            )
            thin.addLine(
                to: CGPoint(
                    x: screen.minX + screen.width * 0.30,
                    y: screen.maxY
                )
            )
            thin.closeSubpath()
            layer.fill(thin, with: .color(.white.opacity(0.025)))
        }

        context.stroke(screenPath, with: .color(.black.opacity(0.75)), lineWidth: 3)
        context.stroke(
            Path(
                roundedRect: screen.insetBy(dx: 1.5, dy: 1.5),
                cornerRadius: max(0, layout.corner - 1.5)
            ),
            with: .color(.white.opacity(0.08)),
            lineWidth: 1
        )
    }

    // MARK: - Marquee

    private func drawMarquee(
        context: inout GraphicsContext,
        layout: ArcadeCabinetLayout
    ) {
        let rect = layout.marqueeRect
        let path = Path(roundedRect: rect, cornerRadius: layout.corner)
        let colors = layout.compact
            ? [
                ArcadePalette.bezel,
                Color(red: 0.10, green: 0.03, blue: 0.20),
                ArcadePalette.base
            ]
            : [
                ArcadePalette.magenta.opacity(0.92),
                ArcadePalette.violet.opacity(0.95),
                ArcadePalette.cyan.opacity(0.80)
            ]
        context.fill(
            path,
            with: .linearGradient(
                Gradient(colors: colors),
                startPoint: CGPoint(x: rect.minX, y: rect.minY),
                endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
            )
        )
        if layout.compact {
            // The card's own header is the marquee name, so the compact strip
            // is a dark lit frame behind it rather than a second title.
            context.fill(
                path,
                with: .radialGradient(
                    Gradient(colors: [
                        ArcadePalette.magenta.opacity(0.18),
                        .clear
                    ]),
                    center: CGPoint(x: rect.midX, y: rect.minY),
                    startRadius: 0,
                    endRadius: rect.width * 0.55
                )
            )
        } else {
            context.fill(
                path,
                with: .linearGradient(
                    Gradient(colors: [
                        .black.opacity(0.10),
                        .black.opacity(0.35)
                    ]),
                    startPoint: CGPoint(x: rect.midX, y: rect.minY),
                    endPoint: CGPoint(x: rect.midX, y: rect.maxY)
                )
            )
        }
        context.stroke(
            path,
            with: .color(ArcadePalette.accent.opacity(layout.compact ? 0.55 : 0.85)),
            lineWidth: layout.compact ? 1 : 1.5
        )
        if !layout.compact {
            context.stroke(
                Path(
                    roundedRect: rect.insetBy(dx: 4, dy: 4),
                    cornerRadius: max(0, layout.corner - 4)
                ),
                with: .color(ArcadePalette.accent.opacity(0.35)),
                lineWidth: 1
            )
        }

        drawBulbs(context: &context, layout: layout)
        if !layout.compact {
            drawMarqueeTitle(context: &context, rect: rect)
        }
    }

    /// A row of lit bulbs along the marquee's bottom edge.
    private func drawBulbs(
        context: inout GraphicsContext,
        layout: ArcadeCabinetLayout
    ) {
        let rect = layout.marqueeRect
        let compact = layout.compact
        let bulbs = compact ? 9 : 13
        let glowRadius: CGFloat = compact ? 3.5 : 5
        let bulbRadius: CGFloat = compact ? 1.6 : 2.2
        for index in 0..<bulbs {
            let t = (CGFloat(index) + 0.5) / CGFloat(bulbs)
            let x = rect.minX + t * rect.width
            let y = rect.maxY - 1
            let color = index % 2 == 0 ? ArcadePalette.accent : Color.white
            context.fill(
                Path(
                    ellipseIn: CGRect(
                        x: x - glowRadius,
                        y: y - glowRadius,
                        width: glowRadius * 2,
                        height: glowRadius * 2
                    )
                ),
                with: .color(color.opacity(compact ? 0.12 : 0.18))
            )
            context.fill(
                Path(
                    ellipseIn: CGRect(
                        x: x - bulbRadius,
                        y: y - bulbRadius,
                        width: bulbRadius * 2,
                        height: bulbRadius * 2
                    )
                ),
                with: .color(color.opacity(0.95))
            )
        }
    }

    private func drawMarqueeTitle(
        context: inout GraphicsContext,
        rect: CGRect
    ) {
        let size = max(8, rect.height * 0.40)
        let title = Text("ARCADE")
            .font(AppTypography.arcade(size))
            .foregroundStyle(.white)
        let shadow = Text("ARCADE")
            .font(AppTypography.arcade(size))
            .foregroundStyle(ArcadePalette.base.opacity(0.75))
        context.draw(
            shadow,
            at: CGPoint(x: rect.midX + 2, y: rect.midY + 2),
            anchor: .center
        )
        context.draw(
            title,
            at: CGPoint(x: rect.midX, y: rect.midY),
            anchor: .center
        )
    }

    // MARK: - Control panel

    private func drawPanel(
        context: inout GraphicsContext,
        layout: ArcadeCabinetLayout
    ) {
        let rect = layout.panelRect
        let path = Path(roundedRect: rect, cornerRadius: layout.corner)
        context.fill(
            path,
            with: .linearGradient(
                Gradient(colors: [
                    Color(red: 0.12, green: 0.10, blue: 0.17),
                    Color(red: 0.03, green: 0.025, blue: 0.06)
                ]),
                startPoint: CGPoint(x: rect.midX, y: rect.minY),
                endPoint: CGPoint(x: rect.midX, y: rect.maxY)
            )
        )
        context.stroke(
            path,
            with: .color(ArcadePalette.cyan.opacity(layout.compact ? 0.22 : 0.30)),
            lineWidth: 1
        )
        context.fill(
            Path(
                CGRect(
                    x: rect.minX,
                    y: rect.minY,
                    width: rect.width,
                    height: 1
                )
            ),
            with: .color(.white.opacity(0.14))
        )

        drawJoystick(context: &context, layout: layout)
        drawPanelButtons(context: &context, layout: layout)

        let size = layout.compact
            ? max(4.5, rect.height * 0.30)
            : max(6, rect.height * 0.20)
        let coin = Text("INSERT COIN")
            .font(AppTypography.arcade(size))
            .foregroundStyle(ArcadePalette.accent)
        context.draw(
            coin,
            at: CGPoint(x: rect.midX, y: rect.midY),
            anchor: .center
        )
    }

    private func drawJoystick(
        context: inout GraphicsContext,
        layout: ArcadeCabinetLayout
    ) {
        let rect = layout.panelRect
        let compact = layout.compact
        let scale: CGFloat = compact ? 0.42 : 1
        let joyX = rect.minX + rect.width * (compact ? 0.10 : 0.14)
        let joyBaseY = rect.midY + rect.height * (compact ? 0.10 : 0.18)
        context.fill(
            Path(
                ellipseIn: CGRect(
                    x: joyX - 16 * scale,
                    y: joyBaseY - 5 * scale,
                    width: 32 * scale,
                    height: 10 * scale
                )
            ),
            with: .color(.black.opacity(0.55))
        )
        var stick = Path()
        stick.move(to: CGPoint(x: joyX, y: joyBaseY))
        stick.addLine(
            to: CGPoint(
                x: joyX,
                y: joyBaseY - rect.height * (compact ? 0.30 : 0.42)
            )
        )
        context.stroke(
            stick,
            with: .color(.white.opacity(0.35)),
            lineWidth: compact ? 1.5 : 3
        )
        let ballY = joyBaseY - rect.height * (compact ? 0.30 : 0.42)
        context.fill(
            Path(
                ellipseIn: CGRect(
                    x: joyX - 7 * scale,
                    y: ballY - 7 * scale,
                    width: 14 * scale,
                    height: 14 * scale
                )
            ),
            with: .radialGradient(
                Gradient(colors: [
                    Color(red: 1.0, green: 0.55, blue: 0.42),
                    ArcadePalette.hot
                ]),
                center: CGPoint(x: joyX - 2 * scale, y: ballY - 2 * scale),
                startRadius: 0,
                endRadius: 9 * scale
            )
        )
    }

    private func drawPanelButtons(
        context: inout GraphicsContext,
        layout: ArcadeCabinetLayout
    ) {
        let rect = layout.panelRect
        let compact = layout.compact
        let scale: CGFloat = compact ? 0.42 : 1
        let colors = [
            ArcadePalette.hot,
            ArcadePalette.accent,
            ArcadePalette.cyan
        ]
        for (index, color) in colors.enumerated() {
            let x = rect.maxX - rect.width
                * ((compact ? 0.08 : 0.10)
                    + CGFloat(index) * (compact ? 0.07 : 0.055))
            let y = rect.midY
            context.fill(
                Path(
                    ellipseIn: CGRect(
                        x: x - 10 * scale,
                        y: y - 10 * scale,
                        width: 20 * scale,
                        height: 20 * scale
                    )
                ),
                with: .color(color.opacity(0.16))
            )
            context.fill(
                Path(
                    ellipseIn: CGRect(
                        x: x - 6.5 * scale,
                        y: y - 6.5 * scale,
                        width: 13 * scale,
                        height: 13 * scale
                    )
                ),
                with: .radialGradient(
                    Gradient(colors: [.white.opacity(0.75), color]),
                    center: CGPoint(x: x - 2 * scale, y: y - 2 * scale),
                    startRadius: 0,
                    endRadius: 8 * scale
                )
            )
        }
    }

    // MARK: - Score

    private func drawScore(
        context: inout GraphicsContext,
        layout: ArcadeCabinetLayout
    ) {
        let screen = layout.screen
        let size = max(6, screen.height * 0.022)
        let y = screen.minY + screen.height * 0.045
        let leftX = screen.minX + screen.width * 0.10
        let rightX = screen.maxX - screen.width * 0.10
        drawScorePair(
            context: &context,
            title: "1UP",
            value: "000000",
            x: leftX,
            y: y,
            titleColor: ArcadePalette.cyan,
            valueColor: .white.opacity(0.85),
            size: size
        )
        drawScorePair(
            context: &context,
            title: "HI-SCORE",
            value: "999990",
            x: rightX,
            y: y,
            titleColor: ArcadePalette.magenta,
            valueColor: ArcadePalette.accent,
            size: size
        )
    }

    private func drawScorePair(
        context: inout GraphicsContext,
        title: String,
        value: String,
        x: CGFloat,
        y: CGFloat,
        titleColor: Color,
        valueColor: Color,
        size: CGFloat
    ) {
        let font = AppTypography.arcade(size)
        context.draw(
            Text(title)
                .font(font)
                .foregroundStyle(titleColor),
            at: CGPoint(x: x, y: y),
            anchor: .center
        )
        context.draw(
            Text(value)
                .font(font)
                .foregroundStyle(valueColor),
            at: CGPoint(x: x, y: y + size * 1.6),
            anchor: .center
        )
    }

    // MARK: - Bezel details

    private func drawBezelDetails(
        context: inout GraphicsContext,
        layout: ArcadeCabinetLayout
    ) {
        let inset = max(2, layout.bezel * 0.45)
        let points = [
            CGPoint(x: inset, y: inset),
            CGPoint(x: layout.rect.maxX - inset, y: inset),
            CGPoint(x: inset, y: layout.rect.maxY - inset),
            CGPoint(x: layout.rect.maxX - inset, y: layout.rect.maxY - inset)
        ]
        for point in points {
            drawScrew(context: &context, point: point)
        }
        context.stroke(
            Path(
                roundedRect: layout.rect.insetBy(dx: 0.5, dy: 0.5),
                cornerRadius: layout.corner
            ),
            with: .color(.white.opacity(0.10)),
            lineWidth: 1
        )
    }

    private func drawScrew(
        context: inout GraphicsContext,
        point: CGPoint
    ) {
        context.fill(
            Path(
                ellipseIn: CGRect(
                    x: point.x - 3,
                    y: point.y - 3,
                    width: 6,
                    height: 6
                )
            ),
            with: .color(.black.opacity(0.55))
        )
        context.fill(
            Path(
                ellipseIn: CGRect(
                    x: point.x - 1.8,
                    y: point.y - 1.8,
                    width: 3.6,
                    height: 3.6
                )
            ),
            with: .color(.white.opacity(0.28))
        )
    }
}
