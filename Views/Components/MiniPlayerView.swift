import SwiftUI

struct MiniPlayerView: View {
    @EnvironmentObject private var player: AudioPlayerService
    @Environment(\.horizonPalette) private var palette
    let onOpen: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let track = player.currentTrack {
                HStack(spacing: HorizonSpacing.x3) {
                    Button(action: onOpen) {
                        HStack(spacing: HorizonSpacing.x3) {
                            ArtworkView(key: track.artworkKey, size: 40, cornerRadius: 8)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(track.title)
                                    .font(HorizonTypography.callout.font.weight(.semibold))
                                    .foregroundStyle(palette.textPrimary.color)
                                    .lineLimit(1)
                                Text(track.artist)
                                    .font(HorizonTypography.caption.font)
                                    .foregroundStyle(palette.textSecondary.color)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: HorizonSpacing.x2)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open Now Playing for \(track.title)")

                    Button {
                        player.togglePlayPause()
                    } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(palette.textPrimary.color)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                }
                .padding(.horizontal, HorizonSpacing.x3)
                .frame(height: 60)

                GeometryReader { proxy in
                    Rectangle()
                        .fill(palette.accentFill.color)
                        .frame(width: proxy.size.width * player.progressFraction, height: 1.5)
                }
                .frame(height: 1.5)
                .background(palette.separator.color)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous)
                .strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline)
        )
        .clipShape(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous))
        .gesture(
            DragGesture(minimumDistance: 18)
                .onEnded { value in
                    if value.translation.height < -28 {
                        onOpen()
                    }
                }
        )
        .accessibilityElement(children: .contain)
    }
}
