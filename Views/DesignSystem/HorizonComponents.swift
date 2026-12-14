import AVKit
import MediaPlayer
import SwiftUI
import UIKit

struct ArtworkView: View {
    let key: String?
    var size: CGFloat = 48
    var cornerRadius: CGFloat = HorizonRadius.small
    @Environment(\.horizonPalette) private var palette

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(palette.surface.color)
            if let image = ArtworkCache.shared.image(for: key) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: max(14, size * 0.32), weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(palette.textTertiary.color)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline)
        )
        .accessibilityHidden(true)
    }
}

struct PlaylistArtworkMosaic: View {
    let keys: [String?]
    var size: CGFloat = 56
    @Environment(\.horizonPalette) private var palette

    var body: some View {
        let corner = HorizonRadius.small
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(palette.surface.color)
            if keys.isEmpty {
                Image(systemName: "music.note.list")
                    .font(.system(size: size * 0.32, weight: .medium))
                    .foregroundStyle(palette.textTertiary.color)
            } else {
                let padded = Array(keys.prefix(4)) + Array(repeating: nil, count: max(0, 4 - keys.count))
                VStack(spacing: 1) {
                    HStack(spacing: 1) {
                        ArtworkView(key: padded[0], size: size / 2 - 1, cornerRadius: 0)
                        ArtworkView(key: padded[1], size: size / 2 - 1, cornerRadius: 0)
                    }
                    HStack(spacing: 1) {
                        ArtworkView(key: padded[2], size: size / 2 - 1, cornerRadius: 0)
                        ArtworkView(key: padded[3], size: size / 2 - 1, cornerRadius: 0)
                    }
                }
                .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline)
        )
        .accessibilityHidden(true)
    }
}

struct HorizonSearchField: View {
    let placeholder: String
    @Binding var text: String
    @Environment(\.horizonPalette) private var palette

    var body: some View {
        HStack(spacing: HorizonSpacing.x2) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(palette.textTertiary.color)
                .accessibilityHidden(true)
            TextField(placeholder, text: $text)
                .font(HorizonTypography.body.font)
                .foregroundStyle(palette.textPrimary.color)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(palette.textTertiary.color)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, HorizonSpacing.x3)
        .frame(height: 44)
        .background(
            RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous)
                .fill(palette.surface.color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: HorizonRadius.medium, style: .continuous)
                .strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline)
        )
    }
}

struct HorizonPrimaryButtonStyle: ButtonStyle {
    @Environment(\.horizonPalette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(HorizonTypography.headline.font)
            .foregroundStyle(palette.onAccent.color)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                Capsule(style: .continuous)
                    .fill(palette.accentFill.color.opacity(configuration.isPressed ? 0.78 : 1))
            )
            .contentShape(Capsule())
    }
}

struct HorizonSecondaryButton: View {
    let title: String
    let systemImage: String?
    let action: () -> Void
    @Environment(\.horizonPalette) private var palette

    init(_ title: String, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: HorizonSpacing.x2) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 14, weight: .semibold))
                }
                Text(title)
                    .font(HorizonTypography.callout.font.weight(.semibold))
            }
            .foregroundStyle(palette.textPrimary.color)
            .padding(.horizontal, HorizonSpacing.x4)
            .frame(height: 42)
            .background(
                Capsule(style: .continuous)
                    .fill(palette.surface.color)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline)
            )
        }
        .buttonStyle(.plain)
    }
}

struct HorizonSectionHeader: View {
    let title: String
    @Environment(\.horizonPalette) private var palette

    var body: some View {
        Text(title.uppercased())
            .font(HorizonTypography.sectionLabel.font)
            .tracking(0.7)
            .foregroundStyle(palette.textTertiary.color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, HorizonSpacing.x1)
            .padding(.top, HorizonSpacing.x2)
    }
}

struct HorizonEmptyState: View {
    let symbol: String
    let title: String
    let message: String
    @Environment(\.horizonPalette) private var palette

    var body: some View {
        VStack(spacing: HorizonSpacing.x3) {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(palette.textTertiary.color)
                .frame(width: 76, height: 76)
                .background(
                    RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous)
                        .fill(palette.surface.color)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: HorizonRadius.large, style: .continuous)
                        .strokeBorder(palette.hairline.color, lineWidth: HorizonStroke.hairline)
                )
                .accessibilityHidden(true)
            Text(title)
                .font(HorizonTypography.title.font)
                .foregroundStyle(palette.textPrimary.color)
                .multilineTextAlignment(.center)
            Text(message)
                .font(HorizonTypography.body.font)
                .foregroundStyle(palette.textSecondary.color)
                .multilineTextAlignment(.center)
                .lineSpacing(HorizonTypography.body.lineSpacing)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 300)
        }
        .padding(.horizontal, HorizonSpacing.x6)
        .padding(.vertical, HorizonSpacing.x12)
        .frame(maxWidth: .infinity)
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct AirPlayRoutePicker: UIViewRepresentable {
    var tint: UIColor

    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = tint
        picker.activeTintColor = tint
        picker.prioritizesVideoDevices = false
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
        uiView.tintColor = tint
        uiView.activeTintColor = tint
    }
}

struct SystemVolumeSlider: UIViewRepresentable {
    var tint: UIColor

    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView()
        view.tintColor = tint
        view.showsVolumeSlider = true
        return view
    }

    func updateUIView(_ uiView: MPVolumeView, context: Context) {
        uiView.tintColor = tint
    }
}

struct StarRatingView: View {
    let rating: Int
    let onSelect: (Int) -> Void
    var size: CGFloat = 16
    @Environment(\.horizonPalette) private var palette

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { star in
                Button {
                    onSelect(star == rating ? 0 : star)
                } label: {
                    Image(systemName: star <= rating ? "star.fill" : "star")
                        .font(.system(size: size, weight: .medium))
                        .foregroundStyle(star <= rating ? palette.accentText.color : palette.textTertiary.color)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Rate \(star) star\(star == 1 ? "" : "s")")
            }
        }
    }
}

extension Color {
    static func horizon(_ value: HorizonColorValue) -> Color { value.color }
}
