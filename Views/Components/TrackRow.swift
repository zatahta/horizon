import SwiftUI

struct TrackRow: View {
    let track: Track
    let showPlayCount: Bool
    let showDuration: Bool
    let showFormatBadge: Bool
    var isSelected: Bool = false
    var isSelectionMode: Bool = false
    @Environment(\.horizonPalette) private var palette

    var body: some View {
        HStack(spacing: HorizonSpacing.x3) {
            if isSelectionMode {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(isSelected ? palette.accentText.color : palette.textTertiary.color)
                    .frame(width: 22)
            }

            ArtworkView(key: track.artworkKey, size: 48, cornerRadius: HorizonRadius.small)

            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(HorizonTypography.body.font.weight(.medium))
                    .foregroundStyle(track.isAvailable ? palette.textPrimary.color : palette.textTertiary.color)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: HorizonSpacing.x1) {
                    if !track.isAvailable {
                        Image(systemName: "externaldrive.badge.exclamationmark")
                            .font(.system(size: 11, weight: .medium))
                        Text("Drive Disconnected") .font(HorizonTypography.footnote.font)
                    } else {
                        Text(track.artist)
                            .font(HorizonTypography.footnote.font)
                            .lineLimit(1)
                        if showFormatBadge {
                            Text("·")
                            Text(track.formatBadge)
                                .font(HorizonTypography.footnote.font)
                                .lineLimit(1)
                        } else if showPlayCount && track.playCount > 0 {
                            Text("·")
                            Text("\(track.playCount) play\(track.playCount == 1 ? "" : "s")")
                                .font(HorizonTypography.footnote.font.monospacedDigit())
                                .lineLimit(1)
                        }
                    }
                }
                .foregroundStyle(track.isAvailable ? palette.textSecondary.color : palette.textTertiary.color)
            }

            Spacer(minLength: HorizonSpacing.x2)

            if showDuration {
                Text(HorizonFormat.duration(track.duration))
                    .font(HorizonTypography.footnote.font.monospacedDigit())
                    .foregroundStyle(palette.textTertiary.color)
                    .fixedSize()
            }
        }
        .padding(.vertical, HorizonSpacing.x2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(track.title), \(track.artist), \(HorizonFormat.duration(track.duration))")
    }
}
