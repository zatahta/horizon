import SwiftUI

struct EmptyLibraryView: View {
    let palette: HorizonPalette

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: HorizonSpacing.x8)

            VStack(spacing: HorizonSpacing.x4) {
                artworkPlaceholder
                    .padding(.bottom, HorizonSpacing.x2)

                Text("No music yet")
                    .font(HorizonTypography.title.font)
                    .foregroundStyle(palette.textPrimary.color)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Music you add to Horizon will appear here.")
                    .font(HorizonTypography.body.font)
                    .foregroundStyle(palette.textSecondary.color)
                    .multilineTextAlignment(.center)
                    .lineSpacing(HorizonTypography.body.lineSpacing)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 320)
            }
            .padding(.horizontal, HorizonSpacing.x6)

            Spacer(minLength: HorizonSpacing.x8)

            Text(buildSummary)
                .font(HorizonTypography.caption.font)
                .monospacedDigit()
                .foregroundStyle(palette.textTertiary.color)
                .padding(.bottom, HorizonSpacing.x4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var artworkPlaceholder: some View {
        ZStack {
            RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous)
                .fill(palette.elevatedSurface.color)
                .frame(width: 152, height: 152)

            RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous)
                .strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline)
                .frame(width: 152, height: 152)

            Image(systemName: "waveform")
                .font(.system(size: 40, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(palette.textSecondary.color)
                .accessibilityHidden(true)
        }
    }

    private var buildSummary: String {
        let info = HorizonBuildInfo.current
        return "\(info.displayName) \(info.versionSummary)"
    }
}
