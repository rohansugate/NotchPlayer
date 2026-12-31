import SwiftUI

struct TransportRow: View {
    @ObservedObject var player: NowPlayingService
    var tint: Color = .primary
    var spacing: CGFloat = 16

    var body: some View {
        let controllable = player.track?.source.isControllable ?? true
        HStack(spacing: spacing) {
            button("backward.fill") { player.previous() }
            button(player.track?.isPlaying == true ? "pause.fill" : "play.fill") {
                player.togglePlayPause()
            }
            button("forward.fill") { player.next() }
        }
        .disabled(!controllable)
        .opacity(controllable ? 1 : 0.35)
    }

    private func button(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 24, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct SelectableCard<Content: View>: View {
    let selected: Bool
    var alignment: Alignment = .leading
    var selectedFillOpacity: Double = 0.18
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: alignment)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        selected
                            ? Color.accentColor.opacity(selectedFillOpacity)
                            : Color.secondary.opacity(0.08)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 1.5)
            )
    }
}
