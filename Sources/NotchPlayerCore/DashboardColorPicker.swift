import SwiftUI

/// The Lyrics pane's word-colour row. Default normally follows the black or
/// white lyric theme; Neon Title, Clouds and Arcade have their own defaults.
/// Album samples the cover, and the presets give the sung word a deliberate
/// colour without making the album's own accent the fallback.
struct LyricAccentPicker: View {
    @Binding var selection: LyricAccent
    let theme: LyricsTheme
    let album: Color
    let style: LyricsStyle
    /// The sky when Clouds is drawn on it, where Default becomes that sky's
    /// sun gold instead of the theme's blue.
    var sky: CloudsSky? = nil
    /// True when Arcade is selected: its Default is coin yellow and the
    /// automatic swatch's hole is the cabinet's dark base.
    var arcade = false
    @FocusState private var focusedChoice: LyricAccent?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Word color")
                    .font(AppTypography.interface(13))
                Spacer(minLength: 8)
                Text(selection.title)
                    .font(AppTypography.interface(11))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 4) {
                ForEach(LyricAccent.allCases) { choice in
                    choiceButton(choice)
                }
            }

            Text("Lines, Stars, Beacon, Neon Title, Clouds and Arcade. Default follows the theme; Neon Title has its own neon, Clouds uses a warm gold on the sky, and Arcade uses coin yellow. Album follows the cover.")
                .font(AppTypography.interface(11))
                .foregroundStyle(Color.primary.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Word color")
    }

    private func choiceButton(_ choice: LyricAccent) -> some View {
        let selected = selection == choice
        let focused = focusedChoice == choice
        let fill = choice.resolved(style: style, theme: theme, album: album, sky: sky)
        return Button {
            selection = choice
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    Circle()
                        .fill(fill)
                        .frame(width: 24, height: 24)
                    // Default is the theme's ink with its background in the
                    // middle, so the swatch reads as automatic rather than
                    // as one more fixed colour.
                    if choice == .theme {
                        Circle()
                            // The hole is the surface the word is drawn on, so
                            // on the sky it is sky, and on Arcade it is the
                            // cabinet's dark base, rather than black or white.
                            .fill(arcade ? ArcadePalette.base : sky?.horizon ?? theme.background)
                            .frame(width: 10, height: 10)
                    }
                    // Album is a cover sample, not a preset; a small wand
                    // marks it even before the pointer help appears.
                    if choice == .album {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(
                                theme == .black ? Color.black.opacity(0.72) : Color.white.opacity(0.88)
                            )
                    }
                    Circle()
                        .strokeBorder(Color.primary.opacity(0.22), lineWidth: 0.8)
                        .frame(width: 24, height: 24)
                    if selected {
                        Circle()
                            .strokeBorder(Color.accentColor, lineWidth: 2)
                            .frame(width: 30, height: 30)
                    }
                    if focused {
                        Circle()
                            .strokeBorder(Color.accentColor.opacity(0.55), lineWidth: 1.5)
                            .frame(width: 34, height: 34)
                    }
                }
                .frame(width: 32, height: 32)

                Text(choice.title)
                    .font(AppTypography.interface(9, weight: selected ? .medium : .regular))
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
                    .lineLimit(1)
            }
            .frame(width: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable()
        .focused($focusedChoice, equals: choice)
        .help(choice.title)
        .accessibilityLabel("\(choice.title) word color")
        .accessibilityValue(selected ? "Selected" : "")
    }
}

/// The Stars style's font row. Rounded is the system rounded face, Serif is
/// New York, and Playfair is the bundled display serif.
struct StarsFontPicker: View {
    @Binding var selection: StarsFont

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Font")
                    .font(AppTypography.interface(13))
                Spacer(minLength: 8)
                Text(selection.title)
                    .font(AppTypography.interface(11))
                    .foregroundStyle(.secondary)
            }

            InterfaceSegmentedPicker(
                options: StarsFont.allCases,
                selection: $selection,
                title: { $0.title }
            )

            Text("Rounded is the system rounded face, Serif is New York, and Playfair is the bundled display serif.")
                .font(AppTypography.interface(11))
                .foregroundStyle(Color.primary.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Font")
    }
}

/// The Terminal style's coding language. The sung words are the same for
/// every choice; the call around them and the syntax colours change, so the
/// screen reads as code in the picked language.
struct TerminalLanguagePicker: View {
    @Binding var selection: TerminalLanguage

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Language")
                    .font(AppTypography.interface(13))
                Spacer(minLength: 8)
                Text(selection.fileName)
                    .font(AppTypography.interface(11))
                    .foregroundStyle(.secondary)
            }

            InterfaceSegmentedPicker(
                options: TerminalLanguage.allCases,
                selection: $selection,
                title: { $0.title }
            )

            Text("The line is typed as code in this language.")
                .font(AppTypography.interface(11))
                .foregroundStyle(Color.primary.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Language")
    }
}

/// The Lyrics pane's Clouds stage row: the black and white stages it shares
/// with every other style, and the sky it keeps for itself. A pill each, with
/// the sky drawn as the gradient it paints, so the choice reads before it is
/// picked.
struct CloudsStagePicker: View {
    @Binding var selection: CloudsStage
    @FocusState private var focusedChoice: CloudsStage?

    var body: some View {
        HStack(spacing: 6) {
            ForEach(CloudsStage.allCases) { stage in
                stageButton(stage)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Background")
    }

    private func stageButton(_ stage: CloudsStage) -> some View {
        let selected = selection == stage
        let focused = focusedChoice == stage
        return Button {
            selection = stage
        } label: {
            HStack(spacing: 6) {
                swatch(stage)
                Text(stage.title)
                    .font(AppTypography.interface(11, weight: .medium))
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06))
            )
            .modifier(CheckFrameProbe(name: "clouds-background-\(stage.rawValue)"))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        focused || selected ? Color.accentColor : Color.primary.opacity(0.12),
                        lineWidth: focused ? 2.5 : (selected ? 1.5 : 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .focusable()
        .focused($focusedChoice, equals: stage)
        .help("\(stage.title) background")
        .accessibilityLabel("\(stage.title) background")
        .accessibilityValue(selected ? "Selected" : "")
    }

    @ViewBuilder
    private func swatch(_ stage: CloudsStage) -> some View {
        switch stage {
        case .black:
            dot(Color.black)
        case .white:
            dot(Color.white)
        case .sky:
            dot(CloudsSky.day.gradient)
        }
    }

    /// One dot with the same hairline border on every stage, so the three read
    /// as one control rather than three unrelated buttons.
    private func dot(_ fill: some ShapeStyle) -> some View {
        Circle()
            .fill(fill)
            .frame(width: 14, height: 14)
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.75))
    }
}

/// The General pane's Dashboard colour row: four swatches and a short
/// explanation of how Album follows the current cover.
struct DashboardColorPicker: View {
    @Binding var selection: DashboardColor
    let albumSwatch: Color?
    @FocusState private var focusedChoice: DashboardColor?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Dashboard color")
                .font(AppTypography.interface(12, weight: .medium))
                .accessibilityHidden(true)

            HStack(spacing: 8) {
                ForEach(DashboardColor.allCases) { choice in
                    colorChoice(choice)
                }
            }

            Text("Gray is the standard window. Album takes a muted tint from the cover of the track that is playing, and stays gray while there is no cover.")
                .font(AppTypography.interface(11))
                // A full secondary label is only 3.77:1 on the palest Album
                // tint; this darker tone clears 4.5:1 there and stays legible
                // on the dark tints too.
                .foregroundStyle(Color.primary.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Dashboard color")
    }

    private func colorChoice(_ choice: DashboardColor) -> some View {
        let selected = selection == choice
        let focused = focusedChoice == choice
        return Button {
            selection = choice
        } label: {
            HStack(spacing: 7) {
                colorDot(for: choice)
                Text(choice.title)
                    .font(AppTypography.interface(11, weight: .medium))
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        focused || selected ? Color.accentColor : Color.primary.opacity(0.12),
                        lineWidth: focused ? 2.5 : (selected ? 1.5 : 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .focusable()
        .focused($focusedChoice, equals: choice)
        .accessibilityLabel("\(choice.title) Dashboard color")
        .accessibilityValue(selected ? "Selected" : "")
    }

    @ViewBuilder
    private func colorDot(for choice: DashboardColor) -> some View {
        switch choice {
        case .gray:
            dot(LinearGradient(
                colors: [Color(white: 0.86), Color(white: 0.58)],
                startPoint: .top,
                endPoint: .bottom
            ))
        case .black:
            dot(Color.black)
        case .white:
            dot(Color.white)
        case .album:
            if let albumSwatch {
                dot(albumSwatch)
            } else {
                dot(
                    LinearGradient(
                        colors: [Color(white: 0.78), Color(white: 0.46)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    note: true
                )
            }
        }
    }

    /// One swatch: a filled dot with the same hairline border everywhere, so
    /// the four choices read as one control.
    private func dot(_ fill: some ShapeStyle, note: Bool = false) -> some View {
        Circle()
            .fill(fill)
            .frame(width: 14, height: 14)
            .overlay {
                if note {
                    Image(systemName: "music.note")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.75))
    }
}
